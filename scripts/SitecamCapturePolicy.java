package io.flutter.plugins.camera;

import androidx.annotation.Keep;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;

/** Experimental, opt-in gate for a fresh still capture. No image buffers or ZSL. */
@Keep
public final class SitecamCapturePolicy {
  private static final long MAX_AGE_MS = 150;
  private static final long MAX_FRAME_GAP_MS = 150;
  private static volatile boolean enabled = false;
  private static volatile long generation;
  private static int direct, normal;
  private static String last = "none";
  private Object session, request;
  private long at = -1;
  private int stable;
  private long observedGeneration = -1;

  public static synchronized void setEnabled(boolean value) {
    if (enabled != value) { generation++; direct = 0; normal = 0; last = "none"; }
    enabled = value;
  }
  public static boolean isEnabled() { return enabled; }
  public static synchronized void record(boolean fast) {
    if (!enabled) return;
    if (fast) direct++; else normal++;
    last = fast ? "direct" : "normal";
  }
  public static synchronized Map<String, Object> stats() {
    Map<String, Object> map = new LinkedHashMap<>();
    map.put("enabled", enabled);
    map.put("direct", direct);
    map.put("normal", normal);
    map.put("last", last);
    return map;
  }

  synchronized void register(Object session, Object request) {
    this.session = session;
    this.request = request;
    clear();
  }
  private void clear() { at = -1; stable = 0; }

  // Only total results of the actual current repeating request are accepted.
  synchronized void observe(Object session, Object request, boolean settled, long now) {
    if (this.session != session || this.request != request || request == null) return;
    if (observedGeneration != generation) { clear(); observedGeneration = generation; }
    if (!enabled || !settled || now < 0) { clear(); return; }
    if (at < 0 || now < at || now - at > MAX_FRAME_GAP_MS) stable = 1;
    else stable = Math.min(2, stable + 1);
    at = now;
  }

  synchronized boolean consume(Object session, Object currentRequest, long now) {
    boolean ok = enabled && observedGeneration == generation && this.session == session && session != null && request != null
        && currentRequest != null && Objects.equals(request, currentRequest)
        && stable >= 2 && at >= 0 && now >= at && now - at <= MAX_AGE_MS;
    // Even when falling back, require new preview samples before trying again.
    clear();
    return ok;
  }
}
