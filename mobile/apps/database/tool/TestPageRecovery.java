package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;

/** Run with assertions and desktop MuPDF JNI. Uses only generated documents. */
public final class TestPageRecovery {
    private static final Rect PAPER=new Rect(0,0,600,840);
    private static String text(String value,int x,int y,int size){
        return "q BT /F "+size+" Tf 1 0 0 1 "+x+" "+y+" Tm ("+value+") Tj ET Q\n";
    }
    private static void fixture(Path path){
        PDFDocument doc=new PDFDocument();
        try{
            PDFObject res=doc.newDictionary(),fonts=doc.newDictionary(),font=doc.newDictionary();
            font.put("Type",doc.newName("Font"));
            font.put("Subtype",doc.newName("Type1"));
            font.put("BaseFont",doc.newName("Helvetica"));
            fonts.put("F",font);res.put("Font",fonts);
            PDFObject states=doc.newDictionary(),fade=doc.newDictionary();
            fade.put("ca",.27f);states.put("Pale",fade);res.put("ExtGState",states);
            PDFObject form=doc.newDictionary(),formRes=doc.newDictionary(),tag=doc.newDictionary();
            form.put("Type",doc.newName("XObject"));form.put("Subtype",doc.newName("Form"));
            form.put("BBox",PAPER);formRes.put("Font",fonts);form.put("Resources",formRes);
            tag.put("Private",doc.newName("Watermark"));form.put("PDFTRON",tag);
            PDFObject objects=doc.newDictionary();
            objects.put("Button",doc.addStream(text("CLICK HERE - ALL SUBJECT PDF",152,20,14),form));
            res.put("XObject",objects);
            for(int i=0;i<6;i++){
                String content=text("Lesson "+i+" total 1234.56",150,400,16)
                    +text("Made with Xodo PDF Reader and Editor",180,825,12);
                if(i==0)content+="q /Button Do Q\n";
                if(i==1)content+="q /Pale gs BT /F 24 Tf .84 .54 -.54 .84 100 240 Tm (Retain my notes) Tj ET Q\n";
                if(i>1)content+="q /Pale gs BT /F 48 Tf .84 .54 -.54 .84 130 290 Tm (READING CLUB) Tj ET Q\n";
                if(i==2)content+="q /Pale gs BT /F 12 Tf .84 .54 -.54 .84 90 230 Tm (Small caption) Tj ET Q\n";
                PDFObject page=doc.addPage(PAPER,0,res,content);
                if(i==0){
                    PDFObject link=doc.newDictionary(),action=doc.newDictionary(),notes=doc.newArray();
                    action.put("S",doc.newName("URI"));action.put("URI",doc.newString("https://t.me/+sample1234"));
                    link.put("Subtype",doc.newName("Link"));link.put("A",action);
                    link.put("Rect",new Rect(150,10,475,40));notes.put(0,doc.addObject(link));
                    page.put("Annots",notes);
                }
                if(i==3){
                    PDFObject link=doc.newDictionary(),action=doc.newDictionary(),notes=doc.newArray();
                    action.put("S",doc.newName("URI"));
                    action.put("URI",doc.newString("https://library.example.org/research/invite/reference"));
                    link.put("Subtype",doc.newName("Link"));link.put("A",action);
                    link.put("Rect",new Rect(150,395,320,415));notes.put(0,doc.addObject(link));
                    page.put("Annots",notes);
                }
                doc.insertPage(i,page);
            }
            doc.save(path.toString(),"compress");
        }finally{doc.destroy();}
    }
    public static void main(String[] args)throws Exception{
        Path dir=Files.createTempDirectory("page-recovery");
        Path input=dir.resolve("input.pdf"),out=dir.resolve("out.pdf"),report=dir.resolve("report");
        try{
            fixture(input);
            byte[] before=Files.readAllBytes(input);
            Map<String,Object> job=new HashMap<>();
            job.put("path",input.toString());job.put("out",out.toString());job.put("report",report.toString());
            job.put("auto",true);job.put("regions",Collections.emptyList());
            if(args.length>0)job.put("cleanupModel",args[0]);
            for(boolean all:new boolean[]{false,true}){
                job.put("allLinks",all);
                LocalPdf.run("erase",job);
                assert Arrays.equals(before,Files.readAllBytes(input));
                List<String> stats=Files.readAllLines(report);
                assert stats.get(0).equals("6")&&stats.get(2).equals(all?"2":"1")&&stats.get(6).equals("2"):stats;
                PDFDocument saved=(PDFDocument)Document.openDocument(out.toString());
                try{
                    assert saved.countPages()==6;
                    for(int i=0;i<6;i++){
                        PDFObject notes=saved.findPage(i).get("Annots");
                        int left=notes.isArray()?notes.size():0;
                        assert left==(!all&&i==3?1:0):"Wrong links left on page "+i;
                        Page page=saved.loadPage(i);
                        try{
                            StructuredText sheet=page.toStructuredText();
                            try{
                                String text=sheet.asText();
                                assert text.contains("Lesson "+i+" total 1234.56"):text;
                                assert i!=1||text.contains("Retain my notes"):text;
                                assert i!=2||text.contains("Small caption"):text;
                                assert !text.contains("Xodo")&&!text.contains("CLICK HERE")&&!text.contains("READING CLUB"):text;
                            }finally{sheet.destroy();}
                        }finally{page.destroy();}
                    }
                }finally{saved.destroy();}
                Files.delete(out);
                Files.delete(report);
            }
            System.out.println("Both link modes, promotion, repeated stamps, rollback, body text and source integrity passed.");
        }finally{
            for(Path path:Arrays.asList(input,out,report,dir))Files.deleteIfExists(path);
        }
    }
}
