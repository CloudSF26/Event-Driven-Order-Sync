# Salesforce order fulfillment demo

A customer changes the delivery address. Later, a sales rep activates the order. This demo shows how Salesforce uses **Change Data Capture** to report the change and **Platform Events** to start fulfillment.

## Change Data Capture — What changed?

When a sales rep saves a new shipping city, Salesforce automatically reports which order changed and which fields the rep edited. You can see the update in the Order Event Monitor. The order stays in draft.

```mermaid
flowchart TD
    A[Sales rep changes the shipping city and saves] --> B[Change Data Capture reports the update]
    B --> C[The Order Event Monitor shows which fields changed]
```

## Platform Events — What happens next?

When the rep activates the order, the demo sends a Platform Event announcing that the order is ready for fulfillment. The same announcement can start several actions at once.

```mermaid
flowchart TD
    A[Sales rep activates the order] --> B[Platform Event announces the order is ready]
    B --> C{Is the item in stock?}
    C -->|Yes| D[Reserve stock and generate a demo tracking number]
    C -->|No| E[Mark the order as backordered]
    B -->|Enterprise customers only| F[Create a high-priority task for the order owner]
```

## Try it in Salesforce

1. Open the draft order with the description **Warehouse demo - Activate me** and find the **Order Event Monitor**.
2. Change **Shipping City** and save. Look under **Live events** for the update.
3. Click **Activate**. After a few seconds, click **Refresh** in the monitor to see the inventory status and demo tracking number.

The demo simulates shipping. No package is sent.
