public class OrderChangeEventHandler {

    private static final Set<String> TRACKED_FIELDS =
        new Set<String>{
            'Status',
            'ShippingStreet',
            'ShippingCity',
            'ShippingState',
            'ShippingPostalCode',
            'ShippingCountry', 'ShippingAddress', 'ShippingCountryCode', 'ShippingStateCode'
        };

    public static void handleEvents(
        List<OrderChangeEvent> events
    ) {
        List<Integration_Event_Log__c> logs = new List<Integration_Event_Log__c>();

        for (OrderChangeEvent eventRecord : events) {

            EventBus.ChangeEventHeader header =
                eventRecord.ChangeEventHeader;

            if (header.changeType == 'UPDATE') {

                Boolean relevantChange = false;

                for (String fieldName : header.changedFields) {
                    if (TRACKED_FIELDS.contains(fieldName) || fieldName.startsWith('ShippingAddress.')) {
                        relevantChange = true;
                        break;
                    }
                }

                if (!relevantChange) {
                    continue;
                }
            }

            for (String recordId : header.recordIds) {
                logs.add(new Integration_Event_Log__c(Source_Record_Id__c=recordId,
                    Channel__c='/data/OrderChangeEvent', Event_Type__c=header.changeType,
                    Replay_Id__c=String.valueOf(eventRecord.ReplayId),
                    Correlation_Id__c=header.transactionKey, Processed_At__c=System.now(),
                    Payload__c=JSON.serialize(header.changedFields),
                    Status__c=header.changeType.contains('GAP')?'Reconcile':'Received'));
            }
        }

        insert as system logs;
    }
}