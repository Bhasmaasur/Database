package app.database.vault;

/** Generated artwork only. Run with -ea after compiling alongside the PDF worker. */
public class TestOutlineStamp {
    private static String group(int sign) {
        StringBuilder b=new StringBuilder("q ");
        int[] corners={0,0,0,1,10,1,10,0,0,0};
        for(int i=0;i<corners.length;i+=2) {
            point(b,sign,corners[i]*60,corners[i+1]*60);
            b.append(i==0?"m ":"l ");
        }
        b.append("h W* n /Faint gs .4 g ");
        for(int i=15;i<580;i+=60){
            point(b,sign,i,12);b.append("m ");
            point(b,sign,i+28,12);point(b,sign,i+28,48);point(b,sign,i,48);b.append("c ");
            point(b,sign,i-10,48);point(b,sign,i-10,12);point(b,sign,i,12);b.append("c h ");
        }
        return b.append("f Q").toString();
    }
    private static void point(StringBuilder b,int sign,int along,int across) {
        double x=96+.6*along+.8*across, y=172+.8*along-.6*across;
        b.append(x).append(' ').append(sign>0?y:800-y).append(' ');
    }
    public static void main(String[] args){
        for(int sign:new int[]{-1,1}){
            String s=group(sign);
            assert OutlineStamp.matches(s,600,800);
            assert OutlineStamp.matches(s.replace(".4 g","1 0 0 rg"),600,800);
            assert !OutlineStamp.matches(s,1200,1600);
            for(String bad:new String[]{s.replace("W* n",""),s.replace("f Q","f"),
                s.replace("f Q","f /Logo Do Q"),s.replace(".4 g","BT (chart) Tj ET .4 g"),
                s.replace("f Q","S Q"),s.replaceFirst(" c "," l "),
                "("+s+")",s.replaceFirst(" m "," re ")}){
                assert !OutlineStamp.matches(bad,600,800);
            }
        }
        System.out.println("Passed diagonal outlines and mixed artwork checks");
    }
}
