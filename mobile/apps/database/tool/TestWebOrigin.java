package app.database.vault;

public final class TestWebOrigin {
    public static void main(String[] args) {
        for (String url : new String[]{"https://example.org/page", "HTTPS://sub.example.org:443/"})
            if (!WebOrigin.allowed(url)) throw new AssertionError("Website blocked");
        for (String url : new String[]{null, "http://example.org", "file:///sample", "content://app/",
                "javascript:void(0)", "https://user@example.org/", "https://127.0.0.1/",
                "https://localhost/", "https://[::1]/", "https://database.invalid/"})
            if (WebOrigin.allowed(url)) throw new AssertionError("Unexpected URL accepted");
        System.out.println("WebOrigin passed");
    }
}
