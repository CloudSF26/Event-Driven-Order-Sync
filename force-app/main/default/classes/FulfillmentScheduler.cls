public without sharing class FulfillmentScheduler implements Schedulable {
    public void execute(SchedulableContext context) {
        Datetime now=System.now();
        if (![SELECT Id FROM Fulfillment_Work__c WHERE Status__c IN ('Pending','Retrying')
              AND (Next_Retry_At__c=null OR Next_Retry_At__c<=:now) WITH SYSTEM_MODE LIMIT 1].isEmpty()) FulfillmentWorker.dispatch();
    }
}
