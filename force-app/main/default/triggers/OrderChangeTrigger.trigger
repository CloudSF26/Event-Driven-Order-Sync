trigger OrderChangeTrigger on OrderChangeEvent (after insert) {
    OrderChangeEventHandler.handleEvents(Trigger.new);
    EventBus.TriggerContext.currentContext().setResumeCheckpoint(Trigger.new[Trigger.size-1].ReplayId);
}
