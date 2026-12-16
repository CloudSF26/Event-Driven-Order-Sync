@IsTest
private class OrderChangeEventHandlerTest {

    @IsTest
    static void testOrderAddressChange() {

        Test.enableChangeDataCapture();

        Order testOrder =
            OrderTestDataFactory.createDraftOrder();

        Test.getEventBus().deliver();

        Test.startTest();

        testOrder.ShippingCity = 'New York';
        update testOrder;

        Test.getEventBus().deliver();

        Test.stopTest();

        System.runAs(new User(Id=UserInfo.getUserId())) {
            if ([SELECT count() FROM PermissionSetAssignment WHERE PermissionSet.Name='Order_Sync_Monitor'
                 AND AssigneeId=:UserInfo.getUserId()]==0) insert new PermissionSetAssignment(AssigneeId=UserInfo.getUserId(),
                PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='Order_Sync_Monitor' LIMIT 1].Id);
        }
        System.runAs(new User(Id=UserInfo.getUserId())) {
            System.assert(!EventMonitorController.recent(testOrder.Id).isEmpty());
        }
        System.assertEquals(1,[SELECT count() FROM Integration_Event_Log__c WHERE Source_Record_Id__c=:testOrder.Id AND Event_Type__c='UPDATE' WITH SYSTEM_MODE],JSON.serialize([SELECT Source_Record_Id__c,Event_Type__c,Payload__c FROM Integration_Event_Log__c WITH SYSTEM_MODE]));
    }
}