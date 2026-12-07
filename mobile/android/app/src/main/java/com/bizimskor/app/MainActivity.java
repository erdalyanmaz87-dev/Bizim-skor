package com.bizimskor.app;

import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import androidx.appcompat.app.AlertDialog;
import androidx.activity.OnBackPressedCallback;
import com.getcapacitor.BridgeActivity;
import com.getcapacitor.ServerPath;
import java.io.File;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends BridgeActivity {
    private static final ExecutorService RELEASE_CHECKS = Executors.newSingleThreadExecutor();
    private static final long CHECK_INTERVAL_MS = 120_000;
    private WebReleaseStore releases;
    private String currentRelease;
    private String deferredRelease;
    private long lastCheck = -CHECK_INTERVAL_MS;
    private boolean active;
    private boolean checking;
    private AlertDialog updateDialog;

    @Override
    public void onResume() {
        super.onResume();
        active = true;
        offerUpdate();
        long now = SystemClock.elapsedRealtime();
        if (checking || now - lastCheck < CHECK_INTERVAL_MS) return;
        lastCheck = now;
        checking = true;
        String activeRelease = currentRelease;
        RELEASE_CHECKS.execute(() -> {
            try {
                synchronized (WebReleaseStore.class) {
                    releases.check(activeRelease);
                }
            } catch (Exception error) {
                Log.i("BizimSkor", "Keeping the current game screens", error);
            } finally {
                runOnUiThread(() -> {
                    checking = false;
                    offerUpdate();
                });
            }
        });
    }

    @Override
    public void onPause() {
        active = false;
        if (updateDialog != null) updateDialog.dismiss();
        super.onPause();
    }

    private void offerUpdate() {
        if (!active || isFinishing() || isDestroyed() || updateDialog != null || getBridge() == null) return;
        File installed = releases.installed();
        if (installed == null || (installed.getName().equals(currentRelease) || installed.getName().equals(deferredRelease))) return;
        updateDialog = new AlertDialog.Builder(this)
            .setTitle("BizimSkor yenilikleri hazır")
            .setMessage("Kaydetmediğin tahminlerin varsa önce kaydet. Yeni ekranlar bir sonraki açılışta da gelir.")
            .setNegativeButton("Sonra", (dialog, button) -> deferredRelease = installed.getName())
            .setPositiveButton("Şimdi Yenile", (dialog, button) -> {
                currentRelease = installed.getName();
                getBridge().setServerBasePath(installed.getAbsolutePath());
            })
            .create();
        updateDialog.setOnCancelListener(dialog -> deferredRelease = installed.getName());
        updateDialog.setOnDismissListener(dialog -> updateDialog = null);
        updateDialog.show();
    }

    @Override
    public void onCreate(Bundle savedInstanceState) {
        releases = new WebReleaseStore(this);
        File installed = releases.installed();
        if (installed != null) {
            currentRelease = installed.getName();
            bridgeBuilder.setServerPath(new ServerPath(ServerPath.PathType.BASE_PATH, installed.getAbsolutePath()));
        }
        registerPlugin(InstallSourcePlugin.class);
        super.onCreate(savedInstanceState);
        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                if (getBridge() == null || getBridge().getWebView() == null) {
                    delegateBack();
                    return;
                }
                getBridge().getWebView().evaluateJavascript(
                    "Boolean(window.BizimSkorAndroidUI && window.BizimSkorAndroidUI.closeRules())",
                    result -> { if (!"true".equals(result)) delegateBack(); }
                );
            }
            private void delegateBack() {
                setEnabled(false);
                getOnBackPressedDispatcher().onBackPressed();
                setEnabled(true);
            }
        });
    }
}
