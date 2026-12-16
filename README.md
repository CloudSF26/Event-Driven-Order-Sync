# Salesforce order sync and fulfillment

An Order activation starts fulfillment. Account, Order and OrderItem changes independently update a local ERP projection. The Salesforce project uses API 68.0. Use [the scoped deployment manifest](manifest/order-sync.xml) to exclude unrelated Experience Cloud metadata.

```mermaid
flowchart LR
  A[Account / Order / OrderItem] --> C[Change Data Capture]
  C --> N[JSforce listener] --> DB[(SQLite)]
  C -->|Order only| L[Integration log]
  O[Activated Order] --> P[After-save Flow and Apex publisher]
  P --> E[After-commit fulfillment event]
  E --> T[Enterprise alert Flow] --> K[Order owner Task]
  E --> S[Apex subscriber] --> W[Pending work]
  W --> Q[Queueable inventory reservation]
  Q -->|Reserved| H[Queueable shipping request]
  Q -->|Unavailable| B[Backordered]
  H --> R[Tracking number on Order]
  S --> L
  Q --> L
  H --> L
  L --> M[Order event monitor]
```

## Salesforce

Use an org with Orders enabled, an active standard price book and the standard Draft and Activated statuses. Review the existing org configuration before deploying. The checked-in WMS configuration enables the Apex simulator. The external endpoint is a reserved invalid domain. Redeploying restores demo mode and sets the desktop Order page to Order Demo Record Page.

```sh
sf project deploy start -o NewDevEd -x manifest/order-sync.xml --dry-run --test-level RunSpecifiedTests --tests OrderChangeEventHandlerTest testFulfillmentEvent
sf project deploy start -o NewDevEd -x manifest/order-sync.xml --test-level RunSpecifiedTests --tests OrderChangeEventHandlerTest testFulfillmentEvent
```

- The publisher uses Order ID and fulfillment version (default 1) as the business key. Increment the version before a deliberate new fulfillment. The platform event UUID traces delivery. It does not replace the business key.
- The subscriber inserts unique work rows. Task markers use a separate key. The Enterprise Flow assigns a high-priority Task to the Order owner. Keep event publish access restricted to trusted integrations.
- Order CDC records the changed field names and replay position. The external consumer owns ERP replication. Apex trigger checkpoints follow successful batch handling. They do not acknowledge external shipping.
- The original Schema_Version_c__c remains for compatibility. Publishers write Schema_Version__c. The Order ERP field is ERP_Order_ID__c.
- The Order Sync Monitor permission set grants access to all integration logs. Limit it to trusted operators who also have Order and CDC access. The desktop Order page includes Order Event Monitor. Live events are filtered by record in the client, so channel access remains sensitive. Refresh to see later worker results.

## Optional local services

Requires Node 20.14+ with npm and Python 3.10+ with SQLite. The Node services pass JSON to a local Python SQLite helper. This is a demo store with one subprocess per transaction. Use a managed database and a persistent connection pool for high throughput.

```sh
npm install --prefix external-consumer
npm test --prefix external-consumer
node mock-erp/server.js
```

The mock binds to 127.0.0.1:3000. POST to /api/v1/inventory/reserve with orderId and items containing sku and quantity. Quantities over 100 simulate backorders. POST to /api/v1/shipments with orderId and reservationId. Supply an Idempotency-Key header on both requests. The mock returns the original result on retry and 409 for conflicting bodies. Set MOCK_FAILURE=503 before startup to simulate an outage. Use synthetic addresses only. The SQLite file contains request bodies.

For the CDC listener, set SF_INSTANCE_URL and a short-lived SF_ACCESS_TOKEN for a dedicated integration user in the local environment. See external-consumer/.env.example. Run from the repository root.

```sh
node external-consumer/index.js
```

The first subscription starts at new events. The consumer filters irrelevant updates, fetches current projections in groups of 100, and commits records and the org/channel offset in one transaction. Deleted records get tombstones. On restart the listener resumes from the stored position. A gap, invalid cursor, missing record or authentication failure stops processing. Reconcile by exporting the affected source projection, comparing IDs and removing stale records, then restart from a fresh baseline with a new SYNC_DB path. Preserve the old file for investigation. No automatic historical backfill is performed.

## Optional external warehouse processing

1. Provision a trusted HTTPS service supporting the two endpoints and durable idempotency. Salesforce cannot call the loopback demo server. Do not expose the unauthenticated mock publicly.
2. Configure Mock_WMS for the approved service using an authenticated named credential and appropriate principal access. The repository contains no external credentials or secrets.
3. Review pending work before clearing Demo Mode on the WMS record in Integration Config. Changing modes allows pending Orders to be sent externally. Finish all simulated reservations first. The worker caps batch size using the configured timeout.
4. Run scripts/apex/scheduleFulfillment.apex once as a dedicated integration user to poll for pending and due retry work every 15 minutes. New activations also dispatch when enabled. Check Scheduled Jobs and Apex Jobs for failures.
5. HTTP 408, 429, 5xx and transport failures retry with exponential delays rounded up to the next polling opportunity. Other failures and exhausted retries enter Dead Letter. Reconcile any existing external shipment before resetting work to Pending. Preserve its key. Review Backordered work manually.
6. Monitor log volume and archive old attempts. A rejected publication request fails the originating save. Reconcile activated Orders against work rows to detect any later publication failures.

## Salesforce demo

No server or API credentials are needed. In Setup, open Custom Metadata Types, then Integration Config → Manage Records → WMS. Leave Is Enabled and Demo Mode selected. The per-line stock limit defaults to 100. Simulate Failure forces repeated HTTP 500 results until disabled or retries are exhausted. It affects all demo work.

Run scripts/apex/createSampleData.apex once in a development org. It creates a dedicated price book, three products and an Enterprise customer. It activates four Orders and leaves one draft for a live demonstration. It refuses to duplicate an existing demo.

| Scenario | Expected outcome |
| --- | --- |
| Success | Reserved inventory and a deterministic DEMO-TRK tracking number |
| Backorder | 101 units exceed the default stock limit. No label is created |
| Permanent failure | DEMO-400 produces a simulated 400 and a dead letter |
| Retry once | DEMO-500 returns 500 on the first inventory attempt, then succeeds on retry |
| Activate me | Draft for screen sharing. Activate it and watch the monitor |

Open the draft in desktop Lightning. Edit its shipping city, save, then activate the Order. Look for the activation event, an Enterprise Task, and successful Inventory and Shipping entries. Refresh the monitor if the page was opened after event delivery. The tracking value and carrier are simulated. No real shipment is created.

Run scripts/apex/scheduleFulfillment.apex once to poll for due work. Four hourly FulfillmentScheduler jobs are staggered at minutes 0, 15, 30 and 45. Each enqueues FulfillmentWorker only if work is due. The first delay is one minute, followed by the next poll. To process due work immediately, run `FulfillmentWorker.dispatch();` in Execute Anonymous. Repeated delivery of the same version does not create another shipment.
