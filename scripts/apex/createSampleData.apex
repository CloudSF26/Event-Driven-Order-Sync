// Seed a single synthetic catalog, four activated scenarios and one fresh draft.
String name='Order Sync Demo — Warehouse';
System.assertEquals(0,[SELECT count() FROM Account WHERE Name=:name],'Demo already exists');
Integration_Config__mdt config=Integration_Config__mdt.getInstance('WMS');
System.assert(config.Demo_Mode__c && config.Is_Enabled__c && !config.Simulate_Failure__c);
Account customer=new Account(Name=name,Customer_Tier__c='Enterprise');
insert customer;
Pricebook2 demo=new Pricebook2(Name=name,IsActive=true);
insert demo;
Id standard=[SELECT Id FROM Pricebook2 WHERE IsStandard=true LIMIT 1].Id;
List<Product2> products=new List<Product2>{
    new Product2(Name='Demo monitor',ProductCode='DEMO-MON',IsActive=true),
    new Product2(Name='Demo invalid request',ProductCode='DEMO-400',IsActive=true),
    new Product2(Name='Demo temporary outage',ProductCode='DEMO-500',IsActive=true)
};
insert products;
List<PricebookEntry> entries=new List<PricebookEntry>();
for (Product2 product:products) entries.add(new PricebookEntry(Pricebook2Id=standard,Product2Id=product.Id,UnitPrice=250,IsActive=true));
insert entries;
entries.clear();
for (Product2 product:products) entries.add(new PricebookEntry(Pricebook2Id=demo.Id,Product2Id=product.Id,UnitPrice=250,IsActive=true));
insert entries;
List<Order> orders=new List<Order>();
for (String scenario:new List<String>{'Success','Backorder','Permanent failure','Retry once','Activate me'}) {
    orders.add(new Order(AccountId=customer.Id,Pricebook2Id=demo.Id,EffectiveDate=Date.today(),
        Status='Draft',Description='Warehouse demo - '+scenario,ShippingCity='Boston',
        ShippingStreet='1 Demo Street',Fulfillment_Version__c=1));
}
insert orders;
List<OrderItem> lines=new List<OrderItem>();
for (Integer i=0;i<orders.size();i++) {
    Integer index=i==2?1:(i==3?2:0);
    lines.add(new OrderItem(OrderId=orders[i].Id,PricebookEntryId=entries[index].Id,Quantity=i==1?101:3,UnitPrice=250));
    System.debug(orders[i].Description+' '+orders[i].Id);
}
insert lines;
orders.remove(4);
for (Order record:orders) record.Status='Activated';
update orders;
