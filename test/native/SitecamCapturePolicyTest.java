package io.flutter.plugins.camera;

public final class SitecamCapturePolicyTest {
  private static int assertions;
  private static void check(boolean condition, String message) {
    if (!condition) throw new AssertionError(message);
    assertions++;
  }
  public static void main(String[] args) {
    Object session = new Object(), otherSession = new Object();
    String request = new String("zoom1/flashOff"), sameSettings = new String("zoom1/flashOff");
    SitecamCapturePolicy g = new SitecamCapturePolicy();
    g.register(session, request);
    check(!SitecamCapturePolicy.isEnabled(), "disabled initially");
    g.observe(session,request,true,100); g.observe(session,request,true,130);
    check(!g.consume(session,sameSettings,150), "disabled gate");
    SitecamCapturePolicy.setEnabled(true);
    g.observe(session,request,true,200);
    check(!g.consume(session,sameSettings,210), "need two frames");
    g.observe(session,request,true,250); g.observe(session,request,true,280);
    check(g.consume(session,sameSettings,300), "fresh two frames");
    check(!g.consume(session,sameSettings,301), "one decision per fresh sample");
    g.observe(session,request,true,350);g.observe(session,request,true,380);
    check(!g.consume(session,sameSettings,531), "stale sample");
    g.observe(session,request,true,600);g.observe(session,request,true,751);
    check(!g.consume(session,sameSettings,755), "frame gap");
    g.observe(session,request,true,800);g.observe(session,request,true,830);g.observe(session,request,false,840);
    check(!g.consume(session,sameSettings,850), "unsettled latest frame");
    g.observe(session,request,true,900);g.observe(session,request,true,930);
    check(!g.consume(otherSession,sameSettings,940), "new session");
    g.observe(session,request,true,1000);g.observe(session,request,true,1030);
    check(!g.consume(session,"zoom2/flashOff",1040), "changed settings");
    g.register(session,sameSettings);
    g.observe(session,request,true,1100);g.observe(session,request,true,1130);
    check(!g.consume(session,sameSettings,1140), "old but equal request rejected");
    g.observe(session,sameSettings,true,1200);g.observe(session,sameSettings,true,1230);
    check(!g.consume(session,sameSettings,1229), "clock moved backwards");
    g.observe(session,sameSettings,true,1300);g.observe(session,sameSettings,true,1330);
    SitecamCapturePolicy.setEnabled(false);SitecamCapturePolicy.setEnabled(true);
    check(!g.consume(session,sameSettings,1340), "toggle invalidates old state");
    g.observe(session,sameSettings,true,1400);g.observe(session,sameSettings,true,1430);
    g.register(otherSession,sameSettings);
    check(!g.consume(otherSession,sameSettings,1440), "session registration clears state");
    SitecamCapturePolicy.record(true);SitecamCapturePolicy.record(false);
    check(SitecamCapturePolicy.stats().get("direct").equals(1), "direct counter");
    check(SitecamCapturePolicy.stats().get("normal").equals(1), "fallback counter");
    check(SitecamCapturePolicy.stats().get("last").equals("normal"), "last choice");
    SitecamCapturePolicy.setEnabled(false);
    check(SitecamCapturePolicy.stats().get("direct").equals(0), "new trial resets counters");
    System.out.println("PASS: " + assertions + " shutter-policy checks");
  }
}
