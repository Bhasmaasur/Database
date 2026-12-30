package app.database.vault;

import java.util.Arrays;
import static app.database.vault.OverlayIndex.*;

public final class TestOverlayIndex {
    private static Mask sample(int opacity){
        byte[] pixels=new byte[160*160];
        for(int y=73;y<86;y++) for(int x=23;x<133;x++)
            if((x+y)%5<3)pixels[y*160+x]=(byte)opacity;
        return Mask.read(pixels,160,160);
    }
    public static void main(String[] args) {
        assert invite("https://t.me/+SampleCode01");
        assert invite("http://telegram.me/joinchat/Example");
        assert invite("https://www.youtube.com/@sample?sub_confirmation=1");
        assert invite("https://chat.whatsapp.com/ExampleCode");
        assert invite("https://discord.gg/example");
        assert invite("tg://join?invite=Invite_123");
        assert invite("https://telegram.dog/+SampleCode");
        assert invite("https://discordapp.com/invite/Example");
        assert !invite("tg://resolve?domain=Example");
        assert !invite("https://youtube.com/watch?v=123%26sub_confirmation=1");
        assert !invite("https://example.org@t.me/+SampleCode");
        assert !invite("tg://join?text=invite=Invite_123");
        for(String link:Arrays.asList("https://t.me/channel/238","https://t.me.example.com/+sample",
              "mailto:test@sample.org","https://www.youtube.com/watch?v=chapter1",
              "https://example.org?ref=https://t.me/+abc123","file:///tmp/test","#page=23"))
            assert !invite(link):link;
        assert sample(255)==null;
        assert Mask.read(new byte[0],2,3)==null;
        assert parse("q 100 0 0 100 20 20 cm /Art Do Q BT (body) Tj ET",0,1,612,792)==null;
        assert parse("(q 100 0 0 100 20 20 cm /Art Do Q)",0,1,612,792)==null;
        assert parse("q 100 0 0 100 20 20 cm /Art Do",0,1,612,792)==null;
        OverlayIndex test=new OverlayIndex(1500);
        Mask stamp=sample(103),header=sample(94);
        for(int i=0;i<1500;i++){
            for(int x:new int[]{20,445})for(int y:new int[]{28,618}){
                Placement p=parse("q 140 0 0 140 "+x+" "+y+" cm /Mark Do Q",i,2,612,792);
                assert p!=null;
                test.observe(p,stamp,612,792);
            }
            Placement logo=parse("q 148 0 0 142 24 622 cm /Header Do Q",i,1,612,792);
            assert !logo.covers(300,65,400,90);
            test.observe(logo,header,612,792);
            Placement banner=parse("q 250 0 0 40 181 742 cm /Join Do Q",i,6,612,792);
            assert banner.covers(181,742,431,782);
            banner.promo=true;
            test.observe(banner,sample(83),612,792);
        }
        test.finish();
        for(int i=0;i<1500;i++){
            assert test.hits(i).size()==5:test.hits(i).size();
            for(Placement p:test.hits(i))assert !p.resource.equals("Header");
        }
        System.out.println("Passed channel filters, isolated draws, ordinary logo protection and 1,500 pages.");
    }
}
