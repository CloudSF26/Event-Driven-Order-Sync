trigger OrderFulfillmentEventTrigger on Order_Fulfillment_Event__e (after insert) {
    FulfillmentEventSubscriber.receive(Trigger.new);
    EventBus.TriggerContext.currentContext().setResumeCheckpoint(Trigger.new[Trigger.size-1].ReplayId);
}
