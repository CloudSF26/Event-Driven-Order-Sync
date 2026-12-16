@IsTest
public class MockWmsHttpResponse implements HttpCalloutMock {
    public Integer code=200;
    public Boolean stock=true;
    public HttpResponse respond(HttpRequest req) {
        System.assertNotEquals(null,req.getHeader('Idempotency-Key'));
        HttpResponse res=new HttpResponse();
        res.setStatusCode(code);
        res.setBody(req.getEndpoint().endsWith('reserve')?
            '{"available":'+stock+',"reservationId":"RES1"}':'{"trackingNumber":"T123","carrier":"Mock"}');
        return res;
    }
}
