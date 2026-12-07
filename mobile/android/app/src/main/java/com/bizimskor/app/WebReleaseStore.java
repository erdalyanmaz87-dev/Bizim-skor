package com.bizimskor.app;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Base64;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Iterator;
import java.util.Locale;
import java.util.regex.Pattern;
import java.util.zip.GZIPInputStream;
import javax.net.ssl.HttpsURLConnection;
import org.json.JSONException;
import org.json.JSONObject;

final class WebReleaseStore {
    private static final String ORIGIN = "https://bizimskor.com/android-web/";
    private static final int MAX_DOWNLOAD = 6 * 1024 * 1024;
    private static final int MAX_EXPANDED = 16 * 1024 * 1024;
    private static final Pattern DIGEST = Pattern.compile("[a-f0-9]{64}");
    private static final Pattern ASSET = Pattern.compile(
        "(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_.-]+\\.(?:js|css|html|png|svg|txt|webmanifest|json)"
    );
    private final Context context;
    private final File root;
    private final SharedPreferences preferences;

    WebReleaseStore(Context context) {
        this.context = context.getApplicationContext();
        root = new File(context.getNoBackupFilesDir(), "android-web-v1");
        preferences = context.getSharedPreferences("android-web-v1", Context.MODE_PRIVATE);
    }

    File installed() {
        String hash = preferences.getString("release", "");
        if (!DIGEST.matcher(hash).matches()) return null;
        File directory = new File(root, hash);
        return new File(directory, "index.html").isFile() ? directory : null;
    }

    boolean check(String activeRelease) throws IOException, JSONException, NoSuchAlgorithmException {
        JSONObject manifest = new JSONObject(new String(fetch("manifest.json", 8192), StandardCharsets.UTF_8));
        if (manifest.getInt("schema") != 1) return false;
        String hash = manifest.getString("sha256");
        int size = manifest.getInt("bytes");
        if (!DIGEST.matcher(hash).matches() || size <= 0 || size > MAX_DOWNLOAD) {
            throw new IOException("Invalid web release manifest");
        }
        File current = installed();
        if (current != null && current.getName().equals(hash)) return false;
        if (current == null && hash.equals(bundledDigest())) return false;

        byte[] compressed = fetch(hash + ".bin", size);
        if (compressed.length != size || !hash.equals(hex(MessageDigest.getInstance("SHA-256").digest(compressed)))) {
            throw new IOException("Web release failed integrity check");
        }

        JSONObject assets;
        try (GZIPInputStream plain = new GZIPInputStream(new ByteArrayInputStream(compressed))) {
            assets = new JSONObject(new String(readLimited(plain, MAX_EXPANDED), StandardCharsets.UTF_8));
        }
        requireAsset(assets, "index.html");
        requireAsset(assets, "account-ui.js");
        requireAsset(assets, "native-push.js");

        if (!root.isDirectory() && !root.mkdirs()) throw new IOException("Web release storage unavailable");
        File ready = new File(root, hash);
        File stage = new File(root, "staging");
        remove(stage);
        if (!stage.mkdir()) throw new IOException("Could not stage web release");
        try {
            Iterator<String> names = assets.keys();
            while (names.hasNext()) {
                String name = names.next();
                if (!ASSET.matcher(name).matches()) throw new IOException("Invalid web asset name");
                File file = new File(stage, name);
                File parent = file.getParentFile();
                if (parent == null || (!parent.isDirectory() && !parent.mkdirs())) {
                    throw new IOException("Could not create web asset directory");
                }
                try (FileOutputStream output = new FileOutputStream(file)) {
                    output.write(Base64.decode(assets.getString(name), Base64.DEFAULT));
                }
            }
            if (!ready.exists() && !stage.renameTo(ready)) throw new IOException("Could not activate web release");
            if (!preferences.edit().putString("release", hash).commit()) throw new IOException("Could not save web release");
            File[] versions = root.listFiles();
            if (versions != null) for (File version : versions) {
                String name = version.getName();
                if (DIGEST.matcher(name).matches() && !name.equals(hash) && !name.equals(activeRelease)) remove(version);
            }
            return true;
        } finally {
            remove(stage);
        }
    }

    private String bundledDigest() {
        try (InputStream stream = context.getAssets().open("public/android-web-release.txt")) {
            return new String(readLimited(stream, 96), StandardCharsets.UTF_8).trim();
        } catch (IOException ignored) {
            return "";
        }
    }

    private static void requireAsset(JSONObject assets, String name) throws IOException {
        if (assets.optString(name).isEmpty()) throw new IOException("A required web asset is missing");
    }

    private static byte[] fetch(String path, int maxBytes) throws IOException {
        HttpsURLConnection request = (HttpsURLConnection) new URL(ORIGIN + path).openConnection();
        request.setConnectTimeout(7000);
        request.setReadTimeout(12000);
        request.setInstanceFollowRedirects(false);
        request.setRequestProperty("Accept-Encoding", "identity");
        request.setUseCaches(false);
        try {
            if (request.getResponseCode() != 200) throw new IOException("Web release unavailable");
            try (InputStream input = request.getInputStream()) {
                return readLimited(input, maxBytes);
            }
        } finally {
            request.disconnect();
        }
    }

    private static byte[] readLimited(InputStream input, int limit) throws IOException {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[16384];
        int size;
        while ((size = input.read(buffer)) != -1) {
            if (output.size() + size > limit) throw new IOException("Web release exceeds limit");
            output.write(buffer, 0, size);
        }
        return output.toByteArray();
    }

    private static String hex(byte[] bytes) {
        StringBuilder text = new StringBuilder(bytes.length * 2);
        for (byte value : bytes) text.append(String.format(Locale.ROOT, "%02x", value & 0xff));
        return text.toString();
    }

    private static void remove(File file) {
        File[] children = file.listFiles();
        if (children != null) for (File child : children) remove(child);
        if (file.exists()) file.delete();
    }
}
