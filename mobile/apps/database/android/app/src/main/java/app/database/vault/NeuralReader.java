package app.database.vault;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import com.googlecode.tesseract.android.ResultIterator;
import com.googlecode.tesseract.android.TessBaseAPI;
import java.io.*;
import java.util.Map;
import org.json.JSONArray;

/** A reusable local English + Devanagari LSTM session on the PDF worker. */
final class NeuralReader {
    private static TessBaseAPI api;
    private static TessBaseAPI open() throws IOException {
        if(api!=null)return api;
        Context ctx=DocumentHost.context;
        File root=new File(ctx.getNoBackupFilesDir(),"ocr-fast-v1");
        File data=new File(root,"tessdata");
        if(!data.isDirectory()&&!data.mkdirs())throw new IOException("OCR storage unavailable");
        for(String name:new String[]{"eng.traineddata","hin.traineddata"}){
            File target=new File(data,name);
            if(!target.isFile()){
                File temp=new File(data,name+".tmp");
                try(InputStream in=ctx.getAssets().open("tessdata/"+name);OutputStream out=new FileOutputStream(temp)){
                    byte[] bytes=new byte[32768];int n;
                    while((n=in.read(bytes))>0)out.write(bytes,0,n);
                }
                if(!temp.renameTo(target))throw new IOException("OCR installation failed");
            }
        }
        TessBaseAPI t=new TessBaseAPI();
        if(!t.init(root.getAbsolutePath()+"/","eng+hin",1)){
            t.recycle();throw new IOException("Model initialization failed");
        }
        api=t;return t;
    }
    static synchronized String banner(int[] pixels,int width,int height) throws IOException {
        TessBaseAPI t=open();
        Bitmap bitmap=Bitmap.createBitmap(pixels,width,height,Bitmap.Config.ARGB_8888);
        try{
            t.setImage(bitmap);t.setPageSegMode(11);
            return t.getUTF8Text();
        }finally{t.clear();bitmap.recycle();}
    }
    static synchronized void run(Map<?,?> args) throws IOException {
        if(Boolean.TRUE.equals(args.get("close"))){
            if(api!=null){api.recycle();api=null;}return;
        }
        TessBaseAPI t=open();
        Bitmap bitmap=BitmapFactory.decodeFile((String)args.get("image"));
        if(bitmap==null)throw new IOException("Unreadable page");
        try{
            double w=bitmap.getWidth(),h=bitmap.getHeight();
            t.setImage(bitmap);
            JSONArray rows=new JSONArray();
            for(int mode:new int[]{3,11}){
                t.setPageSegMode(mode);
                String text=t.getUTF8Text();
                if(text==null||text.trim().isEmpty())continue;
                ResultIterator it=t.getResultIterator();
                if(it==null)continue;
                try{
                    it.begin();
                    do{
                        String line=it.getUTF8Text(2);
                        if(line==null||line.trim().isEmpty()||it.confidence(2)<28)continue;
                        int[] b=it.getBoundingBox(2);
                        if(b!=null&&b.length==4&&b[0]<b[2]&&b[1]<b[3]){
                            JSONArray row=new JSONArray();
                            row.put((Object)(b[0]/w));row.put((Object)(b[1]/h));
                            row.put((Object)(b[2]/w));row.put((Object)(b[3]/h));
                            row.put(line.trim());rows.put(row);
                        }
                    }while(it.next(2));
                }finally{it.delete();}
                if(rows.length()>0)break;
                t.clear();t.setImage(bitmap);
            }
            try(Writer out=new OutputStreamWriter(new FileOutputStream((String)args.get("report")),"UTF-8")){
                out.write(rows.toString());
            }
        }finally{t.clear();bitmap.recycle();}
    }
}
