// Deterministic identifiers let a replay return the same simulated shipment.
public class MockWarehouseService {
    public static WmsService.Result send(Fulfillment_Work__c work, Order source, Integration_Config__mdt cfg) {
        WmsService.Result result = new WmsService.Result();
        String key = work.Idempotency_Key__c;
        Integer limitPerLine = cfg.Mock_Stock_Limit__c == null ? 100 : cfg.Mock_Stock_Limit__c.intValue();
        Boolean stock = true;
        Boolean transientFailure = cfg.Simulate_Failure__c == true;
        Boolean invalid = false;
        for (OrderItem item : source.OrderItems) {
            String sku = item.PricebookEntry.Product2.ProductCode;
            if (item.Quantity > limitPerLine) stock = false;
            if (sku == 'DEMO-400') invalid = true;
            if (sku == 'DEMO-500' && work.Retry_Count__c == 0 && work.Stage__c == 'Inventory')
                transientFailure = true;
        }
        if (invalid || transientFailure) {
            result.code = invalid ? 400 : 500;
            result.retryable = !invalid;
            result.error = 'Demo warehouse HTTP ' + result.code;
        } else if (work.Stage__c == 'Inventory') {
            result.code = 200;
            result.available = stock;
            if (stock) result.reservationId = 'DEMO-RES-' + key;
        } else if (work.Reservation_Id__c == 'DEMO-RES-' + key) {
            result.code = 201;
            result.trackingNumber = 'DEMO-TRK-' + key;
            result.carrier = 'Mock FedEx';
        } else {
            result.code = 400;
            result.error = 'Demo reservation missing or mismatched';
        }
        return result;
    }
}
