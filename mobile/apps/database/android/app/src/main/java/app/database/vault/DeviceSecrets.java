package app.database.vault;

import android.content.Context;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.AtomicFile;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** Atomic, authenticated records outside Android backups. */
public final class DeviceSecrets {
    private static final String PROVIDER = "AndroidKeyStore";
    private static final String ALIAS = "app.database.vault.device.v1";
    private static final String TRANSFORMATION = "AES/GCM/NoPadding";
    private static final int IV_BYTES = 12;
    private static final int TAG_BITS = 128;
    private final File directory;

    public DeviceSecrets(Context context) {
        directory = new File(context.getNoBackupFilesDir(), "device-secrets");
    }

    private static SecretKey key(boolean create) throws Exception {
        KeyStore store = KeyStore.getInstance(PROVIDER);
        store.load(null);
        SecretKey existing = (SecretKey) store.getKey(ALIAS, null);
        if (existing != null) return existing;
        if (!create) throw new GeneralSecurityException("Device key unavailable");
        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER);
        generator.init(new KeyGenParameterSpec.Builder(ALIAS,
                KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true).build());
        return generator.generateKey();
    }

    private AtomicFile record(String name) throws IOException {
        if (!name.matches("[a-zA-Z0-9_]{1,80}")) throw new IOException("Invalid record");
        if (!directory.isDirectory() && !directory.mkdirs()) throw new IOException("Storage unavailable");
        return new AtomicFile(new File(directory, name));
    }

    static byte[] seal(SecretKey key, String name, String value) throws Exception {
        Cipher cipher = Cipher.getInstance(TRANSFORMATION);
        cipher.init(Cipher.ENCRYPT_MODE, key);
        cipher.updateAAD(name.getBytes(StandardCharsets.UTF_8));
        byte[] iv = cipher.getIV();
        if (iv.length != IV_BYTES) throw new GeneralSecurityException("Unsupported IV size");
        byte[] plain = value.getBytes(StandardCharsets.UTF_8);
        try {
            byte[] encrypted = cipher.doFinal(plain);
            byte[] record = Arrays.copyOf(iv, iv.length + encrypted.length);
            System.arraycopy(encrypted, 0, record, iv.length, encrypted.length);
            return record;
        } finally {
            Arrays.fill(plain, (byte) 0);
        }
    }

    static String open(SecretKey key, String name, byte[] record) throws Exception {
        if (record.length < IV_BYTES + TAG_BITS / 8) throw new IOException("Incomplete record");
        Cipher cipher = Cipher.getInstance(TRANSFORMATION);
        cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, record, 0, IV_BYTES));
        cipher.updateAAD(name.getBytes(StandardCharsets.UTF_8));
        byte[] plain = cipher.doFinal(record, IV_BYTES, record.length - IV_BYTES);
        try {
            return new String(plain, StandardCharsets.UTF_8);
        } finally {
            Arrays.fill(plain, (byte) 0);
        }
    }

    public synchronized String read(String name) throws Exception {
        AtomicFile file = record(name);
        if (!file.getBaseFile().exists() && !new File(file.getBaseFile() + ".bak").exists()) return null;
        return open(key(false), name, file.readFully());
    }

    public synchronized void write(String name, String value) throws Exception {
        AtomicFile file = record(name);
        String[] existing = directory.list();
        if (existing == null) throw new IOException("Storage unavailable");
        byte[] bytes = seal(key(existing.length == 0), name, value);
        FileOutputStream out = file.startWrite();
        try {
            out.write(bytes);
            file.finishWrite(out);
        } catch (Exception e) {
            file.failWrite(out);
            throw e;
        }
        if (!value.equals(read(name))) throw new IOException("Record not saved");
    }

    public synchronized void delete(String name) throws IOException {
        AtomicFile file = record(name);
        file.delete();
        if (file.getBaseFile().exists() || new File(file.getBaseFile() + ".bak").exists()
                || new File(file.getBaseFile() + ".new").exists()) throw new IOException("Delete failed");
    }
}
