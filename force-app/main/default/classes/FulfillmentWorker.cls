public without sharing class FulfillmentWorker implements Queueable, Database.AllowsCallouts {
    @TestVisible private static Integration_Config__mdt settings;
    private static Integration_Config__mdt config() {
        return settings==null ? Integration_Config__mdt.getInstance('WMS') : settings;
    }
    public static void dispatch() {
        if (config()?.Is_Enabled__c==true && Limits.getQueueableJobs()<Limits.getLimitQueueableJobs())
            System.enqueueJob(new FulfillmentWorker());
    }
    public void execute(QueueableContext context) {
        Integration_Config__mdt cfg=config();
        if (cfg==null || !cfg.Is_Enabled__c) return;
        Integer timeout=Math.max(1000,Math.min(100000,cfg.Timeout_MS__c.intValue()));
        Integer batchSize=Math.max(1,Math.min(100000/timeout,cfg.Batch_Size__c.intValue()));
        Datetime now=System.now();
        List<Fulfillment_Work__c> due=[
            SELECT Source_Record_Id__c, Idempotency_Key__c, Priority_Tier__c, Reservation_Id__c,
                Stage__c, Status__c, Retry_Count__c, Correlation_Id__c, Event_UUID__c, Replay_Id__c
            FROM Fulfillment_Work__c WHERE Status__c IN ('Pending','Retrying')
            AND (Next_Retry_At__c=null OR Next_Retry_At__c<=:now) WITH SYSTEM_MODE ORDER BY CreatedDate LIMIT :batchSize];
        if (due.isEmpty()) return;
        Map<Id,Fulfillment_Work__c> work=new Map<Id,Fulfillment_Work__c>();
        for (Fulfillment_Work__c w : due) work.put(w.Source_Record_Id__c,w);
        Map<Id,Order> orders=new Map<Id,Order>([SELECT Status, Fulfillment_Version__c, ShippingAddress,
            (SELECT Quantity, PricebookEntry.Product2.ProductCode FROM OrderItems)
            FROM Order WHERE Id IN :work.keySet() WITH SYSTEM_MODE]);
        Map<Id,WmsService.Result> responses=new Map<Id,WmsService.Result>();
        for (Id oid : work.keySet()) responses.put(work.get(oid).Id,WmsService.send(work.get(oid),orders.get(oid),timeout,cfg));
        // Re-check after callouts. Concurrent consumers share the same WMS idempotency keys.
        List<Order> changes=new List<Order>();
        List<Fulfillment_Work__c> updates=new List<Fulfillment_Work__c>();
        List<Integration_Event_Log__c> logs=new List<Integration_Event_Log__c>();
        for (Fulfillment_Work__c current : [SELECT Stage__c,Status__c,Retry_Count__c,Source_Record_Id__c
                FROM Fulfillment_Work__c WHERE Id IN :responses.keySet() WITH SYSTEM_MODE FOR UPDATE]) {
            Fulfillment_Work__c w=work.get(current.Source_Record_Id__c);
            if (current.Stage__c!=w.Stage__c || current.Status__c!=w.Status__c ||
                current.Retry_Count__c!=w.Retry_Count__c) continue;
            WmsService.Result r=responses.get(w.Id);
            Order patch=new Order(Id=w.Source_Record_Id__c,Last_Fulfillment_Attempt__c=now,Fulfillment_Error__c=r.error);
            w.Error_Message__c=r.error;
            w.Next_Retry_At__c=null;
            String stage=w.Stage__c;
            if (r.error!=null) {
                if (r.retryable==true && w.Retry_Count__c<cfg.Max_Retries__c) {
                    w.Status__c='Retrying';
                    w.Next_Retry_At__c=now.addMinutes(cfg.Retry_Interval_Minutes__c.intValue()*
                        Math.min(60,Math.pow(2,w.Retry_Count__c.intValue()).intValue()));
                    w.Retry_Count__c++;
                } else {
                    w.Status__c='Dead Letter';
                    patch.Fulfillment_Status__c='Failed';
                }
            } else if (stage=='Inventory') {
                patch.Inventory_Status__c=r.available?'Reserved':'Unavailable';
                patch.Fulfillment_Status__c=r.available?'Inventory Confirmed':'Backordered';
                w.Status__c=r.available?'Pending':'Backordered';
                w.Reservation_Id__c=r.reservationId;
                w.Retry_Count__c=0;
            } else {
                patch.Tracking_Number__c=r.trackingNumber;
                patch.Shipping_Carrier__c=r.carrier;
                patch.Fulfillment_Status__c='Label Generated';
                w.Status__c='Success';
            }
            if (orders.containsKey(patch.Id) && r.error!='Stale fulfillment version') changes.add(patch);
            Integration_Event_Log__c log=FulfillmentEventSubscriber.audit(w,r.code);
            if (context!=null) log.Async_Job_Id__c=context.getJobId();
            if (w.Status__c=='Pending') {
                log.Status__c='Success';
                w.Stage__c='Shipping';
            }
            logs.add(log);
            updates.add(w);
        }
        update as system changes;
        update as system updates;
        insert as system logs;
        if (!Test.isRunningTest() && [SELECT count() FROM Fulfillment_Work__c WHERE Status__c='Pending' WITH SYSTEM_MODE]>0)
            dispatch();
    }
}
