public class WmsService {
    public class Result {
        public Boolean available;
        public String reservationId;
        public String trackingNumber;
        public String carrier;
        public Integer code;
        public Boolean retryable=false;
        public String error;
    }
    public static Result send(Fulfillment_Work__c w,Order o,Integer timeout,Integration_Config__mdt cfg) {
        Boolean inventory=w.Stage__c=='Inventory';
        Result result=new Result();
        if (o==null || o.Status!='Activated' || o.OrderItems.isEmpty()) {
            result.error='Expected active order with products';
            return result;
        }
        String versionKey=o.Id+'-'+(o.Fulfillment_Version__c==null?1:o.Fulfillment_Version__c.intValue());
        if (w.Idempotency_Key__c!=versionKey) {
            result.error='Stale fulfillment version';
            return result;
        }
        if (cfg.Demo_Mode__c == true) return MockWarehouseService.send(w,o,cfg);
        Map<String,Object> body=new Map<String,Object>{'orderId'=>o.Id,'priority'=>w.Priority_Tier__c};
        if (inventory) {
            List<Object> items=new List<Object>();
            for (OrderItem item : o.OrderItems) {
                items.add(new Map<String,Object>{'sku'=>item.PricebookEntry.Product2.ProductCode,
                    'quantity'=>item.Quantity});
            }
            body.put('items',items);
        } else {
            body.put('reservationId',w.Reservation_Id__c);
            body.put('address',o.ShippingAddress);
        }
        HttpRequest req=new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('callout:Mock_WMS/api/v1/'+(inventory?'inventory/reserve':'shipments'));
        req.setHeader('Content-Type','application/json');
        req.setHeader('Idempotency-Key',w.Idempotency_Key__c+'-'+w.Stage__c);
        req.setTimeout(timeout);
        req.setBody(JSON.serialize(body));
        try {
            HttpResponse res=new Http().send(req);
            Integer code=res.getStatusCode();
            result.code=code;
            if (code==200 || code==201) {
                result=(Result)JSON.deserialize(res.getBody(),Result.class);
                result.code=code;
                result.retryable=false;
                if (inventory ? (result.available==null || (result.available && String.isBlank(result.reservationId)))
                              : String.isBlank(result.trackingNumber)) result.error='Incomplete WMS response';
            } else {
                result.error='WMS HTTP '+code;
                result.retryable=code==408 || code==429 || code>=500;
            }
        } catch (Exception ex) {
            result=new Result();
            result.error='WMS callout or response failure: '+ex.getTypeName();
            result.retryable=true;
        }
        return result;
    }
}
