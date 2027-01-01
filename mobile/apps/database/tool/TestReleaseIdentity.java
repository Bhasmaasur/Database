package app.database.vault;

import java.nio.file.Files;
import java.nio.file.Paths;

public final class TestReleaseIdentity {
    public static void main(String[] args) throws Exception {
        byte[] certificate = Files.readAllBytes(Paths.get(args[0]));
        if (!ReleaseIdentity.matches(certificate)) throw new AssertionError("Release mismatch");
        certificate[certificate.length - 1] ^= 1;
        if (ReleaseIdentity.matches(certificate) || ReleaseIdentity.matches(null)
                || ReleaseIdentity.matches(new byte[0])) throw new AssertionError("Wrong signer accepted");
        System.out.println("Release certificate tests passed");
    }
}
