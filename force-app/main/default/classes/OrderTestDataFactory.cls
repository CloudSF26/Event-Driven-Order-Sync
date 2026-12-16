@IsTest
public class OrderTestDataFactory {
    public static Order createDraftOrder() {
        Account a=new Account(Name='Test Distributor',Customer_Tier__c='Enterprise');
        insert a;
        Id book=Test.getStandardPricebookId();
        Product2 product=new Product2(Name='Monitor',ProductCode='MON',IsActive=true);
        insert product;
        PricebookEntry entry=new PricebookEntry(Product2Id=product.Id,Pricebook2Id=book,UnitPrice=100,IsActive=true);
        insert entry;
        Order o=new Order(AccountId=a.Id,Status='Draft',EffectiveDate=Date.today(),Pricebook2Id=book,
            ShippingStreet='1 Test St',ShippingCity='Boston');
        insert o;
        insert new OrderItem(OrderId=o.Id,PricebookEntryId=entry.Id,Quantity=2,UnitPrice=100);
        return o;
    }
}
