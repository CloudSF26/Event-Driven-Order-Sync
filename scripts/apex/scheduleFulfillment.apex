// Salesforce requires one integer minute per schedule. Stagger four hourly jobs.
Set<String> existing=new Set<String>();
for (CronTrigger job:[SELECT CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.Name LIKE 'Order sync retry%'])
    existing.add(job.CronJobDetail.Name);
for (Integer minute:new List<Integer>{0,15,30,45}) {
    String label='Order sync retry '+minute;
    if (!existing.contains(label)) System.schedule(label,'0 '+minute+' * * * ?',new FulfillmentScheduler());
}
