package app.database.vault;

/** Some office exporters turn a rotated watermark into a single filled path
 * containing many letter outlines. Accept only a self-contained, clipped
 * diagonal band. The caller verifies the translucent graphics state. */
final class OutlineStamp {
    private final WatermarkContent tokens;
    private final float[] v = new float[6];

    private OutlineStamp(String group) {
        tokens = new WatermarkContent(group, null);
    }

    static boolean matches(String group, float width, float height) {
        if (!(width > 0 && height > 0)) return false;
        try {
            return new OutlineStamp(group).read(width, height);
        } catch (NumberFormatException invalid) {
            return false;
        }
    }

    private float number(String s) {
        if (s == null || s.length() > 20) throw new NumberFormatException();
        float n = Float.parseFloat(s);
        if (!(Math.abs(n) < 1000000)) throw new NumberFormatException();
        return n;
    }

    private boolean read(float width, float height) {
        if (!"q".equals(tokens.token())) return false;
        float[] x = new float[4], y = new float[4];
        for (int i = 0; i < 4; i++) {
            x[i] = number(tokens.token());
            y[i] = number(tokens.token());
            if (!(i == 0 ? "m" : "l").equals(tokens.token())) return false;
        }
        String op = tokens.token();
        if (!"h".equals(op) && !"W".equals(op) && !"W*".equals(op)) {
            if (Math.abs(number(op) - x[0]) > 1 || Math.abs(number(tokens.token()) - y[0]) > 1
                    || !"l".equals(tokens.token())) return false;
            op = tokens.token();
        }
        if ("h".equals(op)) op = tokens.token();
        if (!("W".equals(op) || "W*".equals(op)) || !"n".equals(tokens.token())) return false;
        String name = tokens.token();
        if (name == null || !name.startsWith("/") || !"gs".equals(tokens.token())) return false;

        // Either winding and either slope. Reject chart panels, page borders
        // and small tilted labels, even when they have low opacity.
        float ax = x[1]-x[0], ay = y[1]-y[0], bx = x[3]-x[0], by = y[3]-y[0];
        double a = Math.hypot(ax, ay), b = Math.hypot(bx, by);
        if (Math.abs(x[2]-x[0]-ax-bx) > 1 || Math.abs(y[2]-y[0]-ay-by) > 1 ||
                Math.abs(ax*bx + ay*by) > .025*a*b ||
                Math.abs(x[0]+x[2]-width) > .28*width ||
                Math.abs(y[0]+y[2]-height) > .28*height) return false;
        double length = Math.max(a,b), thickness = Math.min(a,b);
        double ux = (a > b ? ax : bx)/length, uy = (a > b ? ay : by)/length;
        if (thickness < 5 || length < 3*thickness || length > 32*thickness ||
                length < .43*Math.hypot(width,height) || length > 1.15*Math.hypot(width,height)
                || Math.min(Math.abs(ux), Math.abs(uy)) < .26) return false;

        int parts = 0, curves = 0, operands = 0;
        boolean open = false, colour = false;
        double low = length, high = 0;
        while ((op = tokens.token()) != null) {
            char ch = op.charAt(0);
            if ((ch >= '0' && ch <= '9') || ch == '.' || ch == '-' || ch == '+') {
                if (operands == 6) return false;
                v[operands++] = number(op);
                continue;
            }
            if (!colour && (("g".equals(op) && operands == 1) ||
                    ("rg".equals(op) && operands == 3) || ("k".equals(op) && operands == 4))) {
                colour = true;
            } else if (!colour) return false;
            else if ("h".equals(op) && operands == 0 && open) open = false;
            else if (("f".equals(op) || "f*".equals(op)) && operands == 0 && !open) {
                return parts >= 4 && curves >= 12 && high-low > .58*length &&
                        "Q".equals(tokens.token()) && tokens.token() == null;
            } else {
                if ("m".equals(op) && !open && operands == 2) {
                    open = true;
                    parts++;
                } else if ("c".equals(op) && open && operands == 6) curves++;
                else if (!("l".equals(op) && open && operands == 2)) return false;
                for (int i = 0; i < operands; i += 2) {
                    double dx = v[i]-x[0], dy = v[i+1]-y[0];
                    double along = dx*ux + dy*uy;
                    double across = (dx*(a > b ? bx : ax) + dy*(a > b ? by : ay))/thickness;
                    if (along < -2 || along > length+2 || across < -2 || across > thickness+2) return false;
                    low = Math.min(low,along);
                    high = Math.max(high,along);
                }
            }
            operands = 0;
        }
        return false;
    }
}
