public with sharing class EventMonitorController {
    @AuraEnabled
    public static List<Integration_Event_Log__c> recent(Id orderId) {
        if (orderId==null || [SELECT count() FROM Order WHERE Id=:orderId WITH USER_MODE]==0)
            return new List<Integration_Event_Log__c>();
        String source=String.valueOf(orderId);
        return [SELECT Id,Event_Type__c,Status__c,Processed_At__c,Error_Message__c,Channel__c,
                Replay_Id__c,Correlation_Id__c,HTTP_Status_Code__c FROM Integration_Event_Log__c
                WHERE Source_Record_Id__c=:source WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 50];
    }
}
