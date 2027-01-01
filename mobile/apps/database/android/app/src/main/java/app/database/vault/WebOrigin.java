package app.database.vault;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.Locale;

public final class WebOrigin {
    private WebOrigin() {}
    public static boolean allowed(String value) {
        if (value == null) return false;
        try {
            URI uri = new URI(value);
            String name = uri.getHost();
            if (!"https".equalsIgnoreCase(uri.getScheme()) || name == null ||
                    uri.getRawUserInfo() != null || uri.getPort() > 65535) return false;
            String host = name.toLowerCase(Locale.ROOT);
            int dot = host.lastIndexOf('.');
            if (dot <= 0 || dot + 1 == host.length() || host.endsWith(".localhost") ||
                    host.startsWith("[") || host.endsWith(".invalid")) return false;
            return host.substring(dot + 1).matches("[a-z][a-z0-9-]*");
        } catch (URISyntaxException invalid) {
            return false;
        }
    }
}
