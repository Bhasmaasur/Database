package app.database.vault;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import java.io.*;
import java.util.Map;
import java.util.zip.DeflaterOutputStream;

/** The preview is independent of the lossless, full-size RGB export. */
final class ScanLight {
    static void run(Map<?,?> a)throws IOException{
        BitmapFactory.Options options=new BitmapFactory.Options();
        options.inMutable=true;
        Bitmap b=BitmapFactory.decodeFile((String)a.get("path"),options);
        if(b==null)throw new IOException("Could not decode camera page");
        try{
            int w=b.getWidth(),h=b.getHeight();
            if(w!=((Number)a.get("width")).intValue()||h!=((Number)a.get("height")).intValue())
                throw new IOException("Unexpected image dimensions");
            PaperLight light=new PaperLight(w,h);
            int[] pixels=new int[w*light.step];
            for(int j=0;j<light.rows;j++){
                int start=j*light.step,rows=Math.min(h-start,light.step);
                b.getPixels(pixels,0,w,0,start,w,rows);
                light.sample(j,pixels,rows);
            }
            try(OutputStream out=new DeflaterOutputStream(new BufferedOutputStream(new FileOutputStream((String)a.get("rgb"))))){
                byte[] rgb=new byte[3*w];
                for(int y=0;y<h;y++){
                    b.getPixels(pixels,0,w,0,y,w,1);
                    light.correct(y,pixels);
                    b.setPixels(pixels,0,w,0,y,w,1);
                    for(int x=0,i=0;x<w;x++){
                        int c=pixels[x];rgb[i++]=(byte)(c>>16);rgb[i++]=(byte)(c>>8);rgb[i++]=(byte)c;
                    }
                    out.write(rgb);
                }
            }
            try(OutputStream out=new BufferedOutputStream(new FileOutputStream((String)a.get("preview")))){
                if(!b.compress(Bitmap.CompressFormat.JPEG,95,out))throw new IOException("Could not write preview");
            }
        }finally{b.recycle();}
    }
}
