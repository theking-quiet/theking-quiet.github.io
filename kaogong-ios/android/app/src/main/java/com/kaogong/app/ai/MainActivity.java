package com.kaogong.app.ai;

import android.os.Bundle;
import android.view.View;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.widget.Toast;
import androidx.activity.OnBackPressedCallback;
import com.getcapacitor.BridgeActivity;

/**
 * Native shell tweaks (2026-12-15, benchmarked against Fenbi's Android app):
 *
 * Back key: the web app is a single-page app with no history entries and no
 * @capacitor/app plugin, so the default behaviour was "back = exit the app
 * instantly", even mid-quiz. Now: if the WebView itself can go back (e.g.
 * the ciyu page), do that; otherwise require a double press within 2s, and
 * then move the task to the background instead of finishing the activity,
 * so quiz state / timers survive and relaunch is instant.
 *
 * WebView: no overscroll glow (the web layer already handles overscroll),
 * offscreen pre-raster for smoother scrolling, geolocation and mixed
 * content explicitly off (the app needs neither; all traffic is https),
 * cache mode left at the platform default so bundled assets + the service
 * worker + Capgo OTA bundles keep working offline exactly as before.
 */
public class MainActivity extends BridgeActivity {

    private long lastBackPressMs = 0L;

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        getOnBackPressedDispatcher()
            .addCallback(
                this,
                new OnBackPressedCallback(true) {
                    @Override
                    public void handleOnBackPressed() {
                        WebView webView = getBridge() != null ? getBridge().getWebView() : null;
                        if (webView != null && webView.canGoBack()) {
                            lastBackPressMs = 0L;
                            webView.goBack();
                            return;
                        }
                        long now = System.currentTimeMillis();
                        if (now - lastBackPressMs < 2000L) {
                            lastBackPressMs = 0L;
                            moveTaskToBack(true);
                        } else {
                            lastBackPressMs = now;
                            Toast.makeText(MainActivity.this, "再按一次退出", Toast.LENGTH_SHORT).show();
                        }
                    }
                }
            );

        WebView webView = getBridge() != null ? getBridge().getWebView() : null;
        if (webView != null) {
            webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
            WebSettings settings = webView.getSettings();
            settings.setOffscreenPreRaster(true);
            settings.setGeolocationEnabled(false);
            settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
            settings.setCacheMode(WebSettings.LOAD_DEFAULT);
        }
    }
}
