package com.bizimskor.app;

import android.content.pm.InstallSourceInfo;
import android.content.pm.PackageManager;
import android.os.Build;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "BizimSkorInstallSource")
public class InstallSourcePlugin extends Plugin {
    private static final String GOOGLE_PLAY = "com.android.vending";

    @PluginMethod
    public void getSource(PluginCall call) {
        JSObject result = new JSObject();
        result.put("googlePlay", installedByGooglePlay());
        call.resolve(result);
    }

    @SuppressWarnings("deprecation")
    private boolean installedByGooglePlay() {
        PackageManager packages = getContext().getPackageManager();
        String appPackage = getContext().getPackageName();
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                InstallSourceInfo source = packages.getInstallSourceInfo(appPackage);
                String initiating = source.getInitiatingPackageName();
                return GOOGLE_PLAY.equals(source.getInstallingPackageName())
                    && (initiating == null || GOOGLE_PLAY.equals(initiating));
            }
            return GOOGLE_PLAY.equals(packages.getInstallerPackageName(appPackage));
        } catch (PackageManager.NameNotFoundException | SecurityException ignored) {
            return false;
        }
    }
}
