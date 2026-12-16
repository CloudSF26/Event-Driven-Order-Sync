public class FulfillmentEventSubscriber {
    public static void receive(List<Order_Fulfillment_Event__e> events) {
        List<Fulfillment_Work__c> work = new List<Fulfillment_Work__c>();
        List<Integration_Event_Log__c> logs = new List<Integration_Event_Log__c>();
        for (Order_Fulfillment_Event__e e : events) {
            if (e.Action_Type__c!='ORDER_ACTIVATED') continue;
            Fulfillment_Work__c w = new Fulfillment_Work__c(Source_Record_Id__c=e.Order_Id__c,
                Idempotency_Key__c=e.Idempotency_Key__c, Priority_Tier__c=e.Priority_Tier__c,
                Status__c='Pending', Stage__c='Inventory', Retry_Count__c=0,
                Correlation_Id__c=e.Correlation_Id__c, Event_UUID__c=e.EventUuid,
                Replay_Id__c=String.valueOf(e.ReplayId));
            try {
                if (String.isBlank(e.Idempotency_Key__c) || String.isBlank(e.Order_Id__c) ||
                    Id.valueOf(e.Order_Id__c).getSObjectType()!=Order.SObjectType)
                    throw new OrderFulfillmentPublisher.PublicationException('Invalid activation');
                work.add(w);
            } catch (Exception ex) {
                w.Status__c='Dead Letter';
                w.Error_Message__c='Invalid order ID or missing key';
                logs.add(audit(w,null));
            }
        }
        Integer i=0;
        Boolean pending=false;
        for (Database.SaveResult result : Database.insert(work,false,AccessLevel.SYSTEM_MODE)) {
            Fulfillment_Work__c w=work[i++];
            if (result.isSuccess()) pending=true;
            else {
                Database.Error err=result.getErrors()[0];
                if (err.getStatusCode()==StatusCode.UNABLE_TO_LOCK_ROW)
                    throw new EventBus.RetryableException('Work row locked');
                w.Status__c=err.getStatusCode()==StatusCode.DUPLICATE_VALUE?'Skipped':'Dead Letter';
                w.Error_Message__c=err.getMessage();
            }
            logs.add(audit(w,null));
        }
        insert as system logs;
        if (pending) FulfillmentWorker.dispatch();
    }
    public static Integration_Event_Log__c audit(Fulfillment_Work__c w,Integer code) {
        return new Integration_Event_Log__c(Source_Record_Id__c=w.Source_Record_Id__c,
            Event_UUID__c=w.Event_UUID__c, Replay_Id__c=w.Replay_Id__c, Status__c=w.Status__c,
            Idempotency_Key__c=w.Idempotency_Key__c, Correlation_Id__c=w.Correlation_Id__c,
            Event_Type__c=w.Stage__c, Channel__c='/event/Order_Fulfillment_Event__e',
            Error_Message__c=w.Error_Message__c, Retry_Count__c=w.Retry_Count__c,
            Next_Retry_At__c=w.Next_Retry_At__c, HTTP_Status_Code__c=code, Processed_At__c=System.now());
    }
}
