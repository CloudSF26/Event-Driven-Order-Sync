public class EnterpriseOrderAlert {
    public class Request {
        @InvocableVariable public Id orderId;
        @InvocableVariable public String tier;
        @InvocableVariable public String action;
        @InvocableVariable public String eventKey;
    }
    @InvocableMethod(label='Notify enterprise order owners')
    public static void notifyOwners(List<Request> requests) {
        Map<Id,String> keys = new Map<Id,String>();
        for (Request r : requests) {
            if (r.tier=='Enterprise' && r.action=='ORDER_ACTIVATED' && String.isNotBlank(r.eventKey))
                keys.put(r.orderId,r.eventKey);
        }
        if (keys.isEmpty()) return;
        List<Task> tasks = new List<Task>();
        List<Fulfillment_Work__c> marks = new List<Fulfillment_Work__c>();
        for (Order o : [SELECT OwnerId FROM Order WHERE Id IN :keys.keySet() AND Status='Activated' WITH SYSTEM_MODE]) {
            marks.add(new Fulfillment_Work__c(Source_Record_Id__c=o.Id, Stage__c='Alert',
                Status__c='Success', Idempotency_Key__c='TASK-'+keys.get(o.Id)));
            tasks.add(new Task(WhatId=o.Id, OwnerId=o.OwnerId, ActivityDate=Date.today(),
                Subject='Enterprise Order Requires Fulfillment', Priority='High', Status='Not Started'));
        }
        List<Task> fresh = new List<Task>();
        Integer i=0;
        for (Database.SaveResult result : Database.insert(marks,false,AccessLevel.SYSTEM_MODE)) {
            if (result.isSuccess()) fresh.add(tasks[i]);
            else if (result.getErrors()[0].getStatusCode()!=StatusCode.DUPLICATE_VALUE)
                throw new OrderFulfillmentPublisher.PublicationException(result.getErrors()[0].getMessage());
            i++;
        }
        insert as system fresh;
    }
}
