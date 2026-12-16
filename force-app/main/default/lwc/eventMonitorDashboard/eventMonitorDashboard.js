import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { LightningElement, api } from 'lwc';
import { subscribe, unsubscribe, onError } from 'lightning/empApi';
import recent from '@salesforce/apex/EventMonitorController.recent';

export default class EventMonitorDashboard extends LightningElement {
    events = [];
    logs = [];
    subscriptions = [];
    paused = false;
    status = 'Connecting';
    error = '';
    sequence = 0;
    currentId;
    @api get recordId() { return this.currentId; }
    set recordId(value) {
        this.currentId = value;
        this.events = [];
        this.logs = [];
        if (value && this.isConnected) this.refresh();
    }
    get toggleLabel() { return this.paused ? 'Resume' : 'Pause'; }
    toggle() { this.paused = !this.paused; }
    clear() { this.events = []; }
    async refresh() {
        const orderId = this.recordId;
        if (!orderId) return;
        try {
            const [rows] = await Promise.all([recent({ orderId }), notifyRecordUpdateAvailable([{ recordId: orderId }])]);
            if (orderId !== this.recordId) return;
            this.error = '';
            this.logs = rows.map(row => ({
                key: row.Id,
                label: new Date(row.Processed_At__c).toLocaleString() + ' · ' +
                    row.Event_Type__c + ' · ' + row.Status__c,
                json: JSON.stringify(row, null, 2)
            }));
        } catch {
            this.error = 'Cannot read processing history. Check monitor permissions.';
        }
    }
    connectedCallback() {
        this.refresh();
        onError(() => { this.status = 'Stream error'; });
        for (const channel of ['/data/OrderChangeEvent', '/event/Order_Fulfillment_Event__e']) {
            subscribe(channel, -1, message => {
                const p = message.data.payload;
                const ids = p.ChangeEventHeader?.recordIds || [p.Order_Id__c];
                if (this.paused || !this.recordId || !ids.includes(this.recordId)) return;
                const safe = p.ChangeEventHeader || {
                    action: p.Action_Type__c, tier: p.Priority_Tier__c, correlation: p.Correlation_Id__c
                };
                this.events = [{
                    key: ++this.sequence, label: new Date().toLocaleTimeString() + ' · ' + channel,
                    json: JSON.stringify(safe, null, 2)
                }, ...this.events].slice(0, 100);
                this.refresh();
            }).then(sub => {
                if (!this.isConnected) {
                    unsubscribe(sub, () => {});
                    return;
                }
                this.subscriptions.push(sub);
                if (this.subscriptions.length === 2) this.status = 'Connected';
            }).catch(() => { this.status = 'Live subscription unavailable'; });
        }
    }
    disconnectedCallback() {
        this.subscriptions.forEach(sub => unsubscribe(sub, () => {}));
        this.subscriptions = [];
    }
}
