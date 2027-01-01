package dev.divit.localvoice;

import android.Manifest;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.inputmethodservice.InputMethodService;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.*;
import java.net.HttpURLConnection;
import java.net.Proxy;
import java.net.URL;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.UUID;

public final class VoiceIme extends InputMethodService {
    private static final int RATE = 16000, HEADER = 44, LIMIT = RATE * 2 * 30;
    private final Handler main = new Handler(Looper.getMainLooper());
    private TextView status;
    private Button record, cancel;
    private boolean editing;
    private Take active;

    private static final class Take {
        final InputConnection editor;
        volatile boolean stopped, cancelled;
        volatile HttpURLConnection request;

        Take(InputConnection editor) { this.editor = editor; }
    }

    @Override public boolean onEvaluateFullscreenMode() { return false; }
    @Override public boolean onEvaluateInputViewShown() { return true; }

    @Override public View onCreateInputView() {
        discard();
        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setBackgroundColor(Color.BLACK);
        int pad = Math.round(16 * getResources().getDisplayMetrics().density);
        panel.setPadding(pad, pad, pad, pad);
        status = new TextView(this);
        status.setGravity(Gravity.CENTER);
        status.setTextColor(Color.WHITE);
        status.setTextSize(18);
        status.setPadding(0, pad, 0, pad);
        panel.addView(status);
        LinearLayout row = new LinearLayout(this);
        panel.addView(row);
        record = button(row, "Record", v -> toggle());
        cancel = button(row, "Cancel", v -> discard());
        button(row, "Back", v -> previous());
        idle();
        return panel;
    }

    private Button button(LinearLayout row, String label, View.OnClickListener action) {
        Button b = new Button(this);
        b.setBackgroundColor(Color.BLACK);
        b.setTextColor(Color.WHITE);
        b.setAllCaps(false);
        b.setText(label);
        b.setOnClickListener(action);
        row.addView(b, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        return b;
    }

    private boolean allowed() {
        EditorInfo info = getCurrentInputEditorInfo();
        if (!editing || info == null) return false;
        int type = info.inputType & InputType.TYPE_MASK_CLASS;
        int variant = info.inputType & InputType.TYPE_MASK_VARIATION;
        if (type == InputType.TYPE_CLASS_NUMBER)
            return variant != InputType.TYPE_NUMBER_VARIATION_PASSWORD;
        return type == InputType.TYPE_CLASS_TEXT
                && variant != InputType.TYPE_TEXT_VARIATION_PASSWORD
                && variant != InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
                && variant != InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD;
    }

    private void controls(String message, boolean canRecord, boolean canCancel) {
        status.setText(message);
        record.setText(active == null ? "Record" : "Stop");
        record.setEnabled(canRecord);
        record.setAlpha(canRecord ? 1f : .4f);
        cancel.setEnabled(canCancel);
        cancel.setAlpha(canCancel ? 1f : .4f);
    }

    private void idle() {
        if (status == null) return;
        boolean enabled = allowed();
        controls(enabled ? "Tap to record (30 s max)" : "Voice unavailable here", enabled, false);
    }

    private void toggle() {
        if (!allowed() || !isInputViewShown()) { discard(); return; }
        if (active != null) {
            active.stopped = true;
            controls("Transcribing…", false, true);
            return;
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            controls("Allow microphone access in Settings", true, false);
            return;
        }
        InputConnection editor = getCurrentInputConnection();
        if (editor == null) return;
        Take take = new Take(editor);
        active = take;
        controls("Recording…", true, true);
        new Thread(() -> transcribe(take), "VoiceCapture").start();
    }

    private void discard() {
        Take take = active;
        active = null;
        if (take != null) {
            take.cancelled = true;
            HttpURLConnection request = take.request;
            if (request != null) new Thread(request::disconnect, "VoiceCancel").start();
        }
        idle();
    }

    private void previous() {
        discard();
        if (!switchToPreviousInputMethod())
            getSystemService(InputMethodManager.class).showInputMethodPicker();
    }

    @Override public void onStartInput(EditorInfo info, boolean restarting) {
        editing = false;
        discard();
        super.onStartInput(info, restarting);
    }

    @Override public void onStartInputView(EditorInfo info, boolean restarting) {
        super.onStartInputView(info, restarting);
        editing = true;
        discard();
    }

    private void leave() { editing = false; discard(); }
    @Override public void onFinishInputView(boolean finishing) { leave(); super.onFinishInputView(finishing); }
    @Override public void onFinishInput() { leave(); super.onFinishInput(); }
    @Override public void onWindowHidden() { leave(); super.onWindowHidden(); }
    @Override public void onUnbindInput() { leave(); super.onUnbindInput(); }
    @Override public void onDestroy() { leave(); super.onDestroy(); }

    private void transcribe(Take take) {
        byte[] wav = new byte[HEADER + LIMIT];
        try {
            int length = capture(take, wav);
            if (take.cancelled) return;
            if (length <= HEADER) throw new IOException();
            main.post(() -> {
                if (active == take) controls("Transcribing…", false, true);
            });
            String text = upload(take, wav, length);
            main.post(() -> finishTake(take, text));
        } catch (Exception ignored) {
            main.post(() -> finishTake(take, null));
        } finally {
            Arrays.fill(wav, (byte) 0);
        }
    }

    private void finishTake(Take take, String text) {
        if (active != take) return;
        active = null;
        if (!allowed() || !isInputViewShown() || getCurrentInputConnection() != take.editor) {
            idle();
            return;
        }
        if (text != null && !text.isEmpty() && take.editor.commitText(text, 1)) {
            previous();
        } else {
            controls(text == null ? "Voice failed. Try again" : "No text inserted", true, false);
        }
    }

    private static int capture(Take take, byte[] wav) throws IOException {
        int channel = AudioFormat.CHANNEL_IN_MONO;
        int format = AudioFormat.ENCODING_PCM_16BIT;
        int min = AudioRecord.getMinBufferSize(RATE, channel, format);
        if (min <= 0 || take.cancelled || take.stopped) throw new IOException();
        ByteBuffer data = ByteBuffer.wrap(wav).order(ByteOrder.LITTLE_ENDIAN);
        data.position(HEADER);
        short[] samples = new short[320];
        AudioRecord mic = new AudioRecord(MediaRecorder.AudioSource.MIC, RATE, channel,
                format, Math.max(min, 8192));
        try {
            if (mic.getState() != AudioRecord.STATE_INITIALIZED || take.cancelled) throw new IOException();
            mic.startRecording();
            if (mic.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) throw new IOException();
            long end = SystemClock.elapsedRealtime() + 30000;
            while (!take.cancelled && !take.stopped && data.hasRemaining()
                    && SystemClock.elapsedRealtime() < end) {
                int n = mic.read(samples, 0, Math.min(samples.length, data.remaining() / 2),
                        AudioRecord.READ_NON_BLOCKING);
                if (n < 0) throw new IOException();
                if (n == 0) SystemClock.sleep(10);
                for (int i = 0; i < n; i++) data.putShort(samples[i]);
            }
        } finally {
            mic.release();
            Arrays.fill(samples, (short) 0);
        }
        int size = data.position();
        data.position(0);
        data.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(size - 8);
        data.put("WAVEfmt ".getBytes(StandardCharsets.US_ASCII)).putInt(16);
        data.putShort((short) 1).putShort((short) 1).putInt(RATE).putInt(RATE * 2);
        data.putShort((short) 2).putShort((short) 16);
        data.put("data".getBytes(StandardCharsets.US_ASCII)).putInt(size - HEADER);
        return size;
    }

    private String upload(Take take, byte[] wav, int length) throws Exception {
        File endpoint = new File(getFilesDir(), "endpoint");
        if (endpoint.length() > 8192) throw new IOException();
        int port;
        String token;
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(
                new FileInputStream(endpoint), StandardCharsets.UTF_8))) {
            port = Integer.parseInt(reader.readLine());
            token = reader.readLine();
            if (port < 1 || port > 65535 || token == null || !token.matches("[!-~]+")
                    || reader.readLine() != null) throw new IOException();
        }
        String boundary = UUID.randomUUID().toString();
        byte[] prefix = ("--" + boundary + "\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\n"
                + "whisper-acft-base\r\n--" + boundary + "\r\n"
                + "Content-Disposition: form-data; name=\"file\"; filename=\"voice.wav\"\r\n"
                + "Content-Type: audio/wav\r\n\r\n").getBytes(StandardCharsets.US_ASCII);
        byte[] suffix = ("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.US_ASCII);
        URL url = new URL("http", "127.0.0.1", port, "/v1/audio/transcriptions");
        HttpURLConnection http = (HttpURLConnection) url.openConnection(Proxy.NO_PROXY);
        try {
            http.setInstanceFollowRedirects(false);
            http.setUseCaches(false);
            http.setConnectTimeout(3000);
            http.setReadTimeout(60000);
            http.setRequestMethod("POST");
            http.setDoOutput(true);
            http.setRequestProperty("Authorization", "Bearer " + token);
            http.setRequestProperty("Content-Type", "multipart/form-data; boundary=" + boundary);
            http.setFixedLengthStreamingMode(prefix.length + length + suffix.length);
            take.request = http;
            if (take.cancelled) throw new IOException();
            try (OutputStream out = http.getOutputStream()) {
                if (take.cancelled) throw new IOException();
                out.write(prefix);
                for (int pos = 0; pos < length; pos += 8192) {
                    if (take.cancelled) throw new IOException();
                    out.write(wav, pos, Math.min(8192, length - pos));
                }
                out.write(suffix);
            }
            if (take.cancelled || http.getResponseCode() != 200) throw new IOException();
            try (InputStream in = http.getInputStream()) {
                ByteArrayOutputStream body = new ByteArrayOutputStream();
                byte[] chunk = new byte[4096];
                int n;
                while ((n = in.read(chunk)) != -1) {
                    if (take.cancelled || body.size() + n > 262144) throw new IOException();
                    body.write(chunk, 0, n);
                }
                Object text = new JSONObject(body.toString("UTF-8")).get("text");
                if (!(text instanceof String)) throw new IOException();
                return ((String) text).trim();
            }
        } finally {
            take.request = null;
            http.disconnect();
        }
    }
}
