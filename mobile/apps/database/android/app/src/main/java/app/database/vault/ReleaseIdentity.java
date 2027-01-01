package app.database.vault;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Locale;

/** SHA-256 of the public signing certificate documented in SECURITY.md. */
public final class ReleaseIdentity {
    private static final String CERTIFICATE =
            "8e713e839f600eb6dfdc4b693283375c50a22be669491cb7ca8a859ed43cb5f9";
    private ReleaseIdentity() {}

    public static boolean matches(byte[] certificate) throws NoSuchAlgorithmException {
        if (certificate == null || certificate.length == 0) return false;
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(certificate);
        StringBuilder hex = new StringBuilder(64);
        for (byte b : digest) hex.append(String.format(Locale.ROOT, "%02x", b & 255));
        return CERTIFICATE.contentEquals(hex);
    }
}
