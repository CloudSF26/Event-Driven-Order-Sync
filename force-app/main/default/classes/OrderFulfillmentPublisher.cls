public class OrderFulfillmentPublisher {
    public class Request {
        @InvocableVariable(required=true) public Id orderId;
    }
    public class PublicationException extends Exception {}
    @InvocableMethod(label='Publish activated orders')
    public static void publish(List<Request> requests) {
        Set<Id> ids = new Set<Id>();
        for (Request r : requests) ids.add(r.orderId);
        List<Order_Fulfillment_Event__e> events = new List<Order_Fulfillment_Event__e>();
        for (Order o : [SELECT AccountId, Account.Customer_Tier__c, Fulfillment_Version__c, TotalAmount
                        FROM Order WHERE Id IN :ids AND Status='Activated' WITH SYSTEM_MODE]) {
            String key = o.Id + '-' + (o.Fulfillment_Version__c == null ? 1 : o.Fulfillment_Version__c.intValue());
            events.add(new Order_Fulfillment_Event__e(Order_Id__c=o.Id, Account_Id__c=o.AccountId,
                Priority_Tier__c=o.Account.Customer_Tier__c, Action_Type__c='ORDER_ACTIVATED',
                Correlation_Id__c=key, Idempotency_Key__c=key, Schema_Version__c='1.0',
                Payload_JSON__c=JSON.serialize(new Map<String,Object>{'totalAmount'=>o.TotalAmount})));
        }
        for (Database.SaveResult result : EventBus.publish(events)) {
            if (!result.isSuccess()) throw new PublicationException(result.getErrors()[0].getMessage());
        }
    }
}
