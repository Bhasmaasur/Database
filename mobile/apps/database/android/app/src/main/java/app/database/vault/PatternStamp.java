package app.database.vault;

import com.artifex.mupdf.fitz.PDFObject;
import java.nio.charset.StandardCharsets;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Recognise an isolated form painted solely with a translucent, slanted
 * text tile. Remove its placement only, never edit a shared tiling resource. */
final class PatternStamp {
    private static final String NUM = "[-+]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)";
    private static final Pattern TILE = Pattern.compile(
        "\\s*(q\\s+)?/Pattern\\s+cs\\s*/([a-zA-Z0-9_.-]+)\\s+scn\\s+" +
        "(?:" + NUM + "\\s+){4}re\\s+(?:f\\*?|F)\\s*(Q)?\\s*");

    static boolean tagged(PDFObject obj) {
        if (!obj.isDictionary()) return false;
        PDFObject oc = obj.get("OC");
        if (oc.isDictionary()) {
            PDFObject label = oc.get("Name");
            if (label.isString() && "watermark".equalsIgnoreCase(label.asString().trim())) return true;
        }
        PDFObject piece = obj.get("PieceInfo");
        if (piece.isDictionary()) {
            PDFObject writer = piece.get("PDFTRON");
            if (writer.isDictionary() && "Watermark".equals(writer.get("Private").asName())) return true;
        }
        PDFObject dict = obj.get("PDFTRON");
        if (!dict.isDictionary()) return false;
        PDFObject role = dict.get("Private");
        return role.isName() && "Watermark".equals(role.asName());
    }

    // Some untagged button stamps accompany a separate page-wide
    // messaging link. Check for a short, explicit invitation in the stamp.
    static boolean invitation(PDFObject item) {
        PDFObject appearance=item.get("AP");
        if(!appearance.isDictionary())return false;
        PDFObject form=appearance.get("N");
        if(!form.isStream()||form.get("Length").asInteger()>8192)return false;
        byte[] data=form.readStream();
        if(data.length>16384)return false;
        return invitationText(new String(data,StandardCharsets.ISO_8859_1));
    }
    static boolean invitationText(String s){
        WatermarkContent in=new WatermarkContent(s,null);
        String token,label=null,last="";
        while((token=in.token())!=null){
            if("BI".equals(token)||"Do".equals(token)||"TJ".equals(token))return false;
            if("literal".equals(token))last=MarginAd.decode(s.substring(in.offset(),in.end()));
            if("Tj".equals(token)){
                if(label!=null)return false;
                label=last.replace("\u0000","").trim();
            }
        }
        return label!=null && label.matches("(?is)^(?:click here|join now|subscribe now)\\b.{0,65}\\b(?:pdfs?|telegram|channel|notes|materials?)\\s*[! .]*$");
    }

    static boolean matches(PDFObject form) {
        if (form.get("Length").asInteger() > 8192) return false;
        PDFObject res = form.get("Resources");
        if (!res.isDictionary()) return false;
        PDFObject patterns = res.get("Pattern");
        PDFObject alpha = res.get("ExtGState");
        if (!patterns.isDictionary() && !alpha.isDictionary()) return false;
        byte[] raw = form.readStream();
        if (raw.length > 16384) return false;
        String body = new String(raw, StandardCharsets.ISO_8859_1);
        // A standalone text form can carry the same graphics state as a tile.
        if (alpha.isDictionary() && body.contains("BT") && textOnly(body, alpha)) return true;
        if (!patterns.isDictionary() || raw.length > 2048) return false;
        Matcher match = TILE.matcher(body);
        if (!match.matches() || (match.group(1) == null) != (match.group(3) == null)) return false;
        PDFObject tile = patterns.get(match.group(2));
        if (!tile.isStream() || tile.get("PatternType").asInteger() != 1 ||
            tile.get("Length").asInteger() > 8192) return false;
        PDFObject resources = tile.get("Resources");
        if (!resources.isDictionary()) return false;
        PDFObject states = resources.get("ExtGState");
        if (!states.isDictionary()) return false;
        byte[] code = tile.readStream();
        return code.length <= 16384 && textOnly(new String(code, StandardCharsets.ISO_8859_1), states);
    }

    private static boolean faded(float a) { return a > 0 && a < .73f; }

    // Test opacity at each actual show operation. Many writers restore
    // both CA and ca to 1 before ET. Those resets must not mask a stamp.
    private static boolean textOnly(String code, PDFObject states) {
        WatermarkContent input = new WatermarkContent(code, states);
        String t, previous = "";
        float fill = 1, stroke = 1, size = 0;
        int mode = 0, count = 0, shown = 0, depth = 0, array = 0;
        boolean inText = false, ended = false, tilted = false, matrix = false, textMatrix = false;
        float[] numbers = new float[6];
        while ((t = input.token()) != null) {
            if ("[".equals(t)) { if (++array > 1) return false; continue; }
            if (array > 0) {
                if ("]".equals(t)) { array--; previous = "]"; count = 0; }
                else if (!"literal".equals(t) && !numeric(t)) return false;
                continue;
            }
            if (numeric(t)) {
                if (count == 6) return false;
                try { numbers[count++] = Float.parseFloat(t); }
                catch (NumberFormatException e) { return false; }
                previous = t;
                continue;
            }
            if (t.startsWith("/") || "literal".equals(t)) {
                previous = t; count = 0; continue;
            }
            switch (t) {
                case "q": if (depth++ != 0 || inText || ended) return false; break;
                case "Q": if (--depth != 0 || !ended) return false; break;
                case "BT": if (inText || ended) return false; inText = true; break;
                case "ET": if (!inText) return false; inText = false; ended = true; break;
                case "cm": case "Tm":
                    if (count != 6) return false;
                    if ("cm".equals(t)) {
                        if (matrix || inText) return false;
                        matrix = true;
                        tilted = OverlayCleaner.tilted(numbers[0],numbers[1],numbers[2],numbers[3]);
                    } else {
                        if (!inText || textMatrix) return false;
                        textMatrix = true;
                        tilted = tilted || OverlayCleaner.tilted(numbers[0],numbers[1],numbers[2],numbers[3]);
                    }
                    break;
                case "gs":
                    if (!previous.startsWith("/")) return false;
                    PDFObject state = states.get(previous.substring(1));
                    if (!state.isDictionary()) return false;
                    PDFObject ca = state.get("ca"), CA = state.get("CA");
                    if (ca.isNumber()) fill = ca.asFloat();
                    if (CA.isNumber()) stroke = CA.asFloat();
                    break;
                case "Tf": if (count != 1) return false; size = Math.abs(numbers[0]); break;
                case "Tr": if (count != 1) return false; mode = (int)numbers[0]; break;
                case "Tj": case "TJ":
                    if (!inText || !tilted || size < 18 || mode < 0 || mode > 2 ||
                        (mode != 1 && !faded(fill)) || (mode != 0 && !faded(stroke)) ||
                        (!"literal".equals(previous) && !"]".equals(previous)) || ++shown > 1)
                        return false;
                    break;
                case "rg": case "RG": case "k": case "K": case "g": case "G":
                case "w": case "Tc": case "Tw": case "Tz": case "Td": case "Ts": break;
                default: return false; // paths, images, clipping and other artwork
            }
            previous = t; count = 0;
        }
        return shown == 1 && ended && depth == 0 && array == 0 && count == 0;
    }

    private static boolean numeric(String t) {
        char c = t.charAt(0);
        return c == '-' || c == '+' || c == '.' || c >= '0' && c <= '9';
    }
}
