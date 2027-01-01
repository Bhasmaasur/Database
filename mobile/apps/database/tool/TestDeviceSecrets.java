package app.database.vault;
import java.util.Arrays;
import javax.crypto.AEADBadTagException;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
public final class TestDeviceSecrets {
    public static void main(String[] args) throws Exception {
        KeyGenerator generator = KeyGenerator.getInstance("AES");
        generator.init(256);
        SecretKey key = generator.generateKey();
        String message = "temporary test value";
        byte[] a = DeviceSecrets.seal(key,"token",message);
        byte[] b = DeviceSecrets.seal(key,"token",message);
        if (Arrays.equals(a,b) || !message.equals(DeviceSecrets.open(key,"token",a)))
            throw new AssertionError("Record round trip failed");
        try {
            DeviceSecrets.open(key,"other",a);
            throw new AssertionError("Name binding failed");
        } catch (AEADBadTagException expected) {}
        a[a.length-1] ^= 1;
        try {
            DeviceSecrets.open(key,"token",a);
            throw new AssertionError("Damaged record was accepted");
        } catch (AEADBadTagException expected) {}
        System.out.println("AES-GCM provider checks passed");
    }
}
