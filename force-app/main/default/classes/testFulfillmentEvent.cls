@IsTest
private class testFulfillmentEvent {
    private static Order activate() {
        FulfillmentWorker.settings=new Integration_Config__mdt(Is_Enabled__c=false);
        Order o=OrderTestDataFactory.createDraftOrder();
        o.Status='Activated';
        update o;
        Test.getEventBus().deliver();
        return o;
    }
    @IsTest static void activation() {
        Test.startTest();
        Order o=activate();
        EventBus.publish(new Order_Fulfillment_Event__e(Order_Id__c=o.Id,Priority_Tier__c='Enterprise',
            Action_Type__c='ORDER_ACTIVATED',Idempotency_Key__c=o.Id+'-1'));
        Test.getEventBus().deliver();
        Test.stopTest();
        System.assertEquals(1,[SELECT count() FROM Fulfillment_Work__c WHERE Stage__c='Inventory' WITH SYSTEM_MODE]);
        System.assertEquals(1,[SELECT count() FROM Task WHERE WhatId=:o.Id WITH SYSTEM_MODE]);
        System.assertEquals(1,[SELECT count() FROM Integration_Event_Log__c WHERE Status__c='Skipped' WITH SYSTEM_MODE]);
    }
    private static void run(Integer code,Boolean stock) {
        MockWmsHttpResponse mock=new MockWmsHttpResponse();
        mock.code=code;
        mock.stock=stock;
        Test.setMock(HttpCalloutMock.class,mock);
        FulfillmentWorker.settings=new Integration_Config__mdt(Is_Enabled__c=true,Demo_Mode__c=false,Max_Retries__c=2,
            Timeout_MS__c=15000,Batch_Size__c=5,Retry_Interval_Minutes__c=1);
        new FulfillmentWorker().execute((QueueableContext)null);
    }
    @IsTest static void shipping() {
        Order o=activate();
        Test.startTest();
        run(200,true);
        System.assertEquals('Shipping',[SELECT Stage__c FROM Fulfillment_Work__c WHERE Status__c='Pending' WITH SYSTEM_MODE].Stage__c);
        Test.stopTest();
    }
    @IsTest static void label() {
        Order o=activate();
        Fulfillment_Work__c w=[SELECT Id FROM Fulfillment_Work__c WHERE Stage__c='Inventory' WITH SYSTEM_MODE];
        w.Stage__c='Shipping';
        w.Reservation_Id__c='RES1';
        update as system w;
        Test.startTest();
        run(201,true);
        Test.stopTest();
        System.assertEquals('T123',[SELECT Tracking_Number__c FROM Order WHERE Id=:o.Id WITH SYSTEM_MODE].Tracking_Number__c);
    }
    @IsTest static void unavailable() {
        Order o=activate();
        Test.startTest();
        run(200,false);
        Test.stopTest();
        System.assertEquals('Backordered',[SELECT Fulfillment_Status__c FROM Order WHERE Id=:o.Id WITH SYSTEM_MODE].Fulfillment_Status__c);
    }
    @IsTest static void failures() {
        Order o=activate();
        Test.startTest();
        run(503,false);
        Test.stopTest();
        Fulfillment_Work__c w=[SELECT Next_Retry_At__c FROM Fulfillment_Work__c WHERE Status__c='Retrying' WITH SYSTEM_MODE];
        System.assertNotEquals(null,w.Next_Retry_At__c);
    }
    @IsTest static void permanentFailure() {
        Order o=activate();
        Fulfillment_Work__c w=[SELECT Id FROM Fulfillment_Work__c WHERE Stage__c='Inventory' WITH SYSTEM_MODE];
        w.Next_Retry_At__c=System.now().addMinutes(-1);
        update as system w;
        Test.startTest();
        run(400,false);
        Test.stopTest();
        System.assertEquals('Dead Letter',[SELECT Status__c FROM Fulfillment_Work__c WHERE Id=:w.Id WITH SYSTEM_MODE].Status__c);
    }
    @IsTest static void demoWarehouse() {
        Order o=activate();
        FulfillmentWorker.settings=new Integration_Config__mdt(Is_Enabled__c=true,Demo_Mode__c=true,
            Max_Retries__c=2,Timeout_MS__c=15000,Batch_Size__c=5,Retry_Interval_Minutes__c=1,Mock_Stock_Limit__c=100);
        Test.startTest();
        FulfillmentWorker worker=new FulfillmentWorker();
        worker.execute((QueueableContext)null);
        worker.execute((QueueableContext)null);
        System.assertEquals(0,Limits.getCallouts());
        Test.stopTest();
        Order actual=[SELECT Tracking_Number__c,Shipping_Carrier__c FROM Order WHERE Id=:o.Id WITH SYSTEM_MODE];
        System.assertEquals('DEMO-TRK-'+o.Id+'-1',actual.Tracking_Number__c);
        System.assertEquals('Mock FedEx',actual.Shipping_Carrier__c);
    }
    @IsTest static void demoFailures() {
        Order o=activate();
        o=[SELECT (SELECT PricebookEntry.Product2.ProductCode,Quantity FROM OrderItems) FROM Order WHERE Id=:o.Id WITH SYSTEM_MODE];
        Integration_Config__mdt cfg=new Integration_Config__mdt(Mock_Stock_Limit__c=1);
        Fulfillment_Work__c w=new Fulfillment_Work__c(Stage__c='Inventory',Retry_Count__c=0);
        System.assertEquals(false,MockWarehouseService.send(w,o,cfg).available);
        cfg.Simulate_Failure__c=true;
        System.assertEquals(500,MockWarehouseService.send(w,o,cfg).code);
        cfg.Simulate_Failure__c=false;
        o.OrderItems[0].PricebookEntry.Product2.ProductCode='DEMO-400';
        System.assertEquals(400,MockWarehouseService.send(w,o,cfg).code);
        o.OrderItems[0].PricebookEntry.Product2.ProductCode='DEMO-500';
        System.assertEquals(true,MockWarehouseService.send(w,o,cfg).retryable);
        w.Retry_Count__c=1;
        System.assertEquals(200,MockWarehouseService.send(w,o,cfg).code);
    }
    @IsTest static void scheduledDispatch() {
        Order o=activate();
        FulfillmentWorker.settings=Integration_Config__mdt.getInstance('WMS');
        Test.startTest();
        new FulfillmentScheduler().execute(null);
        System.assertEquals(1,Limits.getQueueableJobs());
        Test.stopTest();
        System.assertEquals('Shipping',[SELECT Stage__c FROM Fulfillment_Work__c
            WHERE Status__c='Pending' WITH SYSTEM_MODE].Stage__c);
    }
}
