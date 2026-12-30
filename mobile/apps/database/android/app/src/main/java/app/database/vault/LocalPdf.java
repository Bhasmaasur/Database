package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.util.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.regex.*;

/** Operations on the PDF object graph, always saved in a different file. */
public final class LocalPdf {
    private static final Pattern STAMP=Pattern.compile("q\\s+/(Db[0-9]+)\\s+gs\\s+(?:[-+.0-9]+\\s+){6}cm\\s+/(Db[0-9]+)\\s+Do\\s+Q");
    private PDFDocument pdf;
    private File checkpoint;
    private long editBytes;
    static final long BATCH=32L*1024*1024;
    private final Map<?,?> args;
    private int previousProgress=-1;
    // The native PDF worker and Flutter may run on separate isolates. A small
    // private status file needs no document bytes on the UI channel.
    void progress(int value){
        if(value<=previousProgress || !(args.get("status") instanceof String))return;
        previousProgress=value;
        try(FileOutputStream f=new FileOutputStream((String)args.get("status"))){
            f.write(Integer.toString(value).getBytes(StandardCharsets.US_ASCII));
        }catch(IOException ignored){ /* Display progress is optional. */ }
    }
    private int links,marks,redactions,annotations,forms,images;
    final BitSet promotions=new BitSet(),preserved=new BitSet();
    private final BitSet otherChanges=new BitSet();
    final StampLabels stamps;
    private long imageBytes;
    private PDFObject hiddenFont;
    private LocalPdf(PDFDocument p,Map<?,?> a){
        pdf=p;args=a;
        stamps=new StampLabels(new CleanupModel((String)a.get("cleanupModel")));
    }
    public static void run(String op,Map<?,?> args) throws IOException {
        LocalPdf job=new LocalPdf(open((String)args.get("path"),args),args);
        try{job.apply(op);}
        finally{
            job.stamps.model.close();
            job.pdf.destroy();
            if(job.checkpoint!=null)job.checkpoint.delete();
        }
    }

    private static PDFDocument open(String path,Map<?,?> args) throws IOException {
        Document doc=Document.openDocument(path);
        boolean ok=false;
        try{
            if(!(doc instanceof PDFDocument) || (doc.needsPassword() && !doc.authenticatePassword(
                args.get("password")==null?"":(String)args.get("password"))))
                throw new IOException("Cannot open PDF");
            ok=true;
            return (PDFDocument)doc;
        }finally{if(!ok)doc.destroy();}
    }

    // Only one open working copy survives each checkpoint. Retain the original
    // file, page tree, bookmarks, annotations and encryption settings.
    PDFDocument checkpoint(int pages) throws IOException {
        File dir=new File((String)args.get("out")).getParentFile();
        if(dir==null || !dir.isDirectory())throw new IOException("No working folder");
        File next=File.createTempFile("erase-", ".pdf",dir);
        PDFDocument loaded=null;
        try{
            pdf.save(next.getAbsolutePath(),"garbage=compact,compress");
            loaded=open(next.getAbsolutePath(),args);
            if(loaded.countPages()!=pages || pdf.isUnencryptedPDF()!=loaded.isUnencryptedPDF())
                throw new IOException("Could not verify working copy");
            PDFDocument old=pdf;
            pdf=loaded;loaded=null;
            old.destroy();
            if(checkpoint!=null)checkpoint.delete();
            checkpoint=next;
            editBytes=0;
            Context.emptyStore();
            return pdf;
        }finally{
            if(loaded!=null)loaded.destroy();
            if(next!=checkpoint)next.delete();
        }
    }

    private PDFObject compressed(byte[] data){
        java.util.zip.Deflater zip=new java.util.zip.Deflater(3);
        Buffer buffer=new Buffer();
        try{
            zip.setInput(data);zip.finish();
            byte[] block=new byte[16384];
            while(!zip.finished()){
                int n=zip.deflate(block);
                buffer.writeBytesFrom(block,0,n);
                editBytes+=n;
            }
            PDFObject dict=pdf.newDictionary();
            dict.put("Filter",pdf.newName("FlateDecode"));
            return pdf.addRawStream(buffer,dict);
        }finally{zip.end();buffer.destroy();}
    }
    private String name(PDFObject object,String key){
        PDFObject item=object.get(key);
        return item.isName()?item.asName():"";
    }
    // Some PDF writers label the stamp appearance, leaving its Name as Unknown.
    static boolean stamped(PDFObject annotation){
        PDFObject appearance=annotation.get("AP");
        return appearance.isDictionary() && PatternStamp.tagged(appearance.get("N"));
    }
    private int cleanMargins(PDFObject page, boolean linked, Integer logo) throws IOException {
        PDFObject box=page.getInheritable("MediaBox");
        if(!box.isArray() || box.size()!=4 || Math.abs(box.get(0).asFloat())>1 ||
            Math.abs(box.get(1).asFloat())>1)return 0;
        float width=box.get(2).asFloat(), height=box.get(3).asFloat();
        PDFObject c=page.get("Contents");
        int total=0;
        for(int k=0;k<(c.isArray()?c.size():1);k++){
            PDFObject stream=c.isArray()?c.get(k):c;
            if(!stream.isStream() || stream.get("Length").asInteger()>4194304)continue;
            byte[] raw=stream.readStream();
            if(raw.length>4194304)continue;
            String original=new String(raw,StandardCharsets.ISO_8859_1);
            String source=original;
            if(logo!=null && logo==k){
                Backdrop b=Backdrop.inspect(source,page.getInheritable("Resources"),width,height);
                if(b!=null)source=b.strip(source);
            }
            String clean=MarginAd.strip(source,width,height,linked);
            if(clean==original)continue;
            // A second sweep catches multiple wrappers. Re-read the replacement
            // to verify that the page points to the edited bytes.
            for(int attempt=0;attempt<3;attempt++){
                PDFObject copy=compressed(clean.getBytes(StandardCharsets.ISO_8859_1));
                if(c.isArray())c.put(k,copy);else page.put("Contents",copy);
                total++;
                PDFObject saved=c.isArray()?c.get(k):page.get("Contents");
                String written=new String(saved.readStream(),StandardCharsets.ISO_8859_1);
                if(!written.equals(clean))throw new IOException("PDF overlay update did not persist");
                clean=MarginAd.strip(written,width,height,linked);
                if(clean==written)break;
                if(attempt==2)throw new IOException("Too many nested promotional layers");
            }
        }
        return total;
    }

    public static final class TextLoss extends IOException {
        TextLoss(int page){
            super("Cleanup would remove document text on page "+page+". Your original is unchanged. Try Links only.");
        }
    }

    private static void verifyLinks(PDFObject notes) throws IOException {
        if(!notes.isArray())return;
        for(int i=notes.size()-1;i>=0;i--){
            PDFObject type=notes.get(i).get("Subtype");
            if(type.isName()&&"Link".equals(type.asName()))notes.delete(i);
        }
        for(int i=0;i<notes.size();i++){
            PDFObject type=notes.get(i).get("Subtype");
            if(type.isName()&&"Link".equals(type.asName()))throw new IOException("PDF link removal failed");
        }
    }

    // Compare against the source without explicitly tagged watermark blocks.
    // Never infer that an arbitrary faded or diagonal sentence is disposable.
    private boolean retained(PDFDocument original,PDFDocument candidate,int i){
        boolean promo=promotions.get(i);
        Map<String,Integer> remaining=PageText.read(candidate,i,promo,stamps);
        if(PageText.retained(PageText.read(original,i,promo,stamps),remaining))return true;
        LocalPdf reference=new LocalPdf(original,args);
        PDFObject page=original.findPage(i),old=page.get("Contents");
        // A page can share its Contents array with another page.
        if(old.isArray()){
            PDFObject copy=original.newArray();
            for(int n=0;n<old.size();n++)copy.put(n,old.get(n));
            page.put("Contents",copy);
        }
        try{
            reference.scanContents(page,true,false,i);
            return reference.marks>0&&PageText.retained(PageText.read(original,i,promo,stamps),remaining);
        }finally{
            if(old.isNull())page.delete("Contents");else page.put("Contents",old);
        }
    }

    // Roll back only risky page artwork before image processing. Preserve the
    // existing page object, annotations, link decisions, bookmarks and boxes.
    // Graft the resources too, since a shared nested Form may have been edited.
    private void recoverText(Map<Integer,Integer> edits,BitSet changed,BitSet layers,
                             BitSet wide,boolean margins) throws IOException {
        if(edits.isEmpty())return;
        PDFDocument original=open((String)args.get("path"),args);
        PDFGraftMap copies=null;
        try{
            int checked=0;
            for(Map.Entry<Integer,Integer> edit:edits.entrySet()){
                if(++checked%32==0)Context.emptyStore();
                int i=edit.getKey();
                if(retained(original,pdf,i))continue;
                if(copies==null)copies=pdf.newPDFGraftMap();
                PDFObject source=original.findPage(i),page=pdf.findPage(i);
                PDFObject content=source.get("Contents"),resources=source.getInheritable("Resources");
                if(content.isNull())page.delete("Contents");
                else if(content.isArray()){
                    PDFObject array=pdf.newArray();
                    for(int k=0;k<content.size();k++)array.put(k,copies.graftObject(content.get(k)));
                    page.put("Contents",array);
                }else page.put("Contents",copies.graftObject(content));
                if(resources.isDictionary())page.put("Resources",copies.graftObject(resources));
                preserved.set(i);
                wide.clear(i);
                layers.clear(i);
                marks-=edit.getValue();
                // Retry only the narrow, isolated margin patterns. Text and
                // OCR are still checked after the final copy is reopened.
                int prior=marks;
                scanContents(page,true,false,i);
                PDFObject tagged=page.get("Contents");
                if(margins && tagged.isArray()){
                    PDFObject copy=pdf.newArray();
                    for(int n=0;n<tagged.size();n++)copy.put(n,tagged.get(n));
                    page.put("Contents",copy);
                }
                int safe=margins?cleanMargins(page,promotions.get(i),null):0;
                if(safe>0&&!retained(original,pdf,i))page.put("Contents",tagged);
                else marks+=safe;
                if(prior==marks&&!otherChanges.get(i))changed.clear(i);
            }
        }finally{
            if(copies!=null)copies.destroy();
            original.destroy();
        }
    }

    private void apply(String op) throws IOException{
        if(op.equals("readBatch")){PageReader.read(pdf,args);return;}
        if(op.equals("scanBatch")){PageReader.images(pdf,args);return;}
        boolean erase=op.equals("erase");
        BitSet changed=new BitSet(), layers=new BitSet(), wide=new BitSet();
        Map<Integer,Integer> edits=new LinkedHashMap<>();
        OverlayCleaner cleaner=new OverlayCleaner();
        boolean removeLinks=erase||op.equals("links")||op.equals("clean");
        boolean linksOnly=erase&&Boolean.TRUE.equals(args.get("linksOnly"));
        boolean allLinks=!erase||!Boolean.FALSE.equals(args.get("allLinks"));
        boolean findLayers=erase&&(linksOnly||Boolean.TRUE.equals(args.get("auto")));
        OverlayIndex overlays=new OverlayIndex(pdf.countPages(),stamps.model);
        boolean removeMarks=(erase&&!linksOnly)||op.equals("marks")||op.equals("clean");
        boolean inspect=op.equals("inspect");
        boolean margins=erase&&!linksOnly&&Boolean.TRUE.equals(args.get("auto"))&&!Boolean.FALSE.equals(args.get("banners"));
        int strips=0;
        PDFObject trailer=pdf.getTrailer(),root=trailer.get("Root");
        if(removeLinks||removeMarks||inspect||op.equals("tag")){
            final int pages=pdf.countPages();
            if(findLayers&&!linksOnly)stamps.index(pdf);
            Map<Integer,Integer> logos=findLayers?Backdrop.index(this,pdf,pages,overlays,margins):Collections.emptyMap();
            for(int i=0;i<pages;i++){
                if(erase)progress(12+(int)(48L*i/pages));
                if(erase && i>0 && i%48==0)Context.emptyStore();
                if(erase && editBytes>=BATCH){
                    checkpoint(pages);
                    cleaner=new OverlayCleaner(); // indirect IDs may change
                    trailer=pdf.getTrailer();root=trailer.get("Root");
                }
                int before=links+marks, previousMarks=marks;
                boolean promo=false;
                PDFObject page=pdf.findPage(i),notes=page.get("Annots");
                if(notes.isArray())for(int n=notes.size()-1;n>=0;n--){
                    PDFObject item=notes.get(n);
                    String kind=name(item,"Subtype");
                    annotations++;
                    if(kind.equals("Link")){
                        boolean promotion=erase&&overlays.promotional(i,item);
                        boolean selected=allLinks||promotion;
                        if(selected)links++;
                        promo|=promotion;
                        if(removeLinks&&selected)notes.delete(n);
                    }
                    if(!linksOnly && (kind.equals("Watermark")||(kind.equals("Stamp")&&(name(item,"Name").equalsIgnoreCase("Watermark")||stamped(item))))){
                        marks++;if(removeMarks)notes.delete(n);
                    }
                    if(kind.equals("Redact"))redactions++;
                    if(kind.equals("Widget"))forms++;
                }
                if(erase && allLinks)verifyLinks(notes);
                if(promo)promotions.set(i);
                int direct=marks;
                if(findLayers){
                    int detached=overlays.strip(pdf,page,i,linksOnly);
                    if(detached>0){
                        marks+=detached;
                        layers.set(i);
                        logos.remove(i);
                    }
                }
                if(margins && promo && notes.isArray()){
                    for(int n=notes.size()-1;n>=0;n--){
                        PDFObject item=notes.get(n);
                        if("Stamp".equals(name(item,"Subtype")) && PatternStamp.invitation(item)){
                            notes.delete(n);marks++;direct++;
                        }
                    }
                }
                if(margins){
                    int removed=cleanMargins(page,promo,logos.get(i));
                    if(removed>0){marks+=removed;strips+=removed;layers.set(i);}
                }
                if(removeMarks||inspect||op.equals("tag"))scanContents(page,removeMarks,op.equals("tag"),i);
                if(linksOnly){
                    if(before!=links+marks){changed.set(i);page.delete("Thumb");}
                    continue;
                }
                if(erase){
                    PDFObject contents=page.get("Contents"), resources=page.getInheritable("Resources");
                    boolean auto=Boolean.TRUE.equals(args.get("auto"));
                    cleaner.wideForm=false;
                    cleaner.patternFound=false;
                    PDFObject mediaBox=page.getInheritable("MediaBox");
                    int extra=0;
                    for(int k=0;k<(contents.isArray()?contents.size():1);k++){
                        PDFObject stream=contents.isArray()?contents.get(k):contents;
                        extra+=cleaner.clean(stream,resources,promo,auto,mediaBox);
                    }
                    marks+=extra;
                    if(marks>direct)edits.put(i,marks-direct);
                    if(before!=links+direct)otherChanges.set(i);
                    if(extra>0)editBytes+=cleaner.editedBytes;
                    cleaner.editedBytes=0;
                    if(cleaner.wideForm)wide.set(i);
                    if(cleaner.patternFound || (marks>previousMarks&&(extra>1||promo&&extra>0)))layers.set(i);
                    if(before!=links+marks){changed.set(i);page.delete("Thumb");}
                }
            }
        }
        if(strips>0){
            PDFObject info=trailer.get("Info");
            if(info.isDictionary()){
                PDFObject subject=info.get("Subject");
                if(subject.isString() && MarginAd.promotion(subject.asString(),true))info.delete("Subject");
            }
        }
        if(erase){
            if(!linksOnly)recoverText(edits,changed,layers,wide,margins);
            ScanEraser.run(this,pdf,args,changed,links,marks,layers,wide,editBytes);
            if(!changed.isEmpty()){
                progress(98);
                PDFDocument saved=open((String)args.get("out"),args);
                PDFDocument original=null;
                try{
                    if(!linksOnly)original=open((String)args.get("path"),args);
                    if(saved.countPages()!=pdf.countPages() || saved.isUnencryptedPDF()!=pdf.isUnencryptedPDF())
                        throw new IOException("PDF verification failed");
                    BitSet verify=(BitSet)changed.clone();
                    verify.or(preserved);
                    for(int i=verify.nextSetBit(0);i>=0;i=verify.nextSetBit(i+1)){
                        if(original!=null&&!retained(original,saved,i))throw new TextLoss(i+1);
                        PDFObject notes=saved.findPage(i).get("Annots");
                        if(notes.isArray())for(int j=0;j<notes.size();j++){
                            if("Link".equals(name(notes.get(j),"Subtype"))&&(allLinks||overlays.promotional(i,notes.get(j))))
                                throw new IOException("Could not verify link removal");
                        }
                    }
                }finally{saved.destroy();if(original!=null)original.destroy();}
                progress(99);
            }
            return;}
        if(inspect){
            for(int i=1;i<pdf.countObjects();i++){
                try{
                    PDFObject obj=pdf.newIndirect(i,0).resolve();
                    if(obj!=null&&obj.isDictionary()&&"Image".equals(name(obj,"Subtype"))){
                        images++; imageBytes+=Math.max(0,obj.get("Length").asInteger());
                    }
                }catch(RuntimeException ignored){}
            }
        }
        if(op.equals("privacy")){
            trailer.delete("Info");
            root.delete("Metadata");
            root.delete("PieceInfo");
            root.delete("DatabaseLabel");
            for(int i=0;i<pdf.countPages();i++){
                PDFObject page=pdf.findPage(i);
                page.delete("Metadata");page.delete("PieceInfo");
                PDFObject ann=page.get("Annots");
                if(ann.isArray())for(int n=0;n<ann.size();n++){
                    PDFObject a=ann.get(n);
                    if(!"Widget".equals(name(a,"Subtype"))){a.delete("T");a.delete("M");a.delete("CreationDate");}
                }
            }
        }
        if(op.equals("label"))root.put("DatabaseLabel",pdf.newString((String)args.get("label")));
        if(op.equals("flatten"))pdf.bake(true,true);
        if(op.equals("ocr")||op.equals("replace"))textLayer(op.equals("replace"));
        if(args.get("report")!=null){
            try(PrintWriter w=new PrintWriter((String)args.get("report"),"UTF-8")){
                w.println("Clickable links: "+links);
                w.println("Identified watermark elements: "+marks);
                w.println("Annotations: "+annotations);
                w.println("Pending redaction areas: "+redactions);
                w.println("Form widgets: "+forms);
                if(inspect){
                    w.println("Image objects: "+images+" ("+imageBytes/1024+" KiB of encoded streams)");
                    w.println("XML metadata: "+(root.get("Metadata").isStream()?"present":"none detected"));
                    w.println("Embedded files tree: "+(root.get("Names").get("EmbeddedFiles").isDictionary()?"present":"none detected"));
                    for(String key:new String[]{"Author","Creator","Producer","Title","Subject","Keywords","CreationDate","ModDate"}){
                        PDFObject value=trailer.get("Info").get(key);
                        if(value.isString())w.println(key+": "+value.asString());
                    }
                    if(root.get("DatabaseLabel").isString())w.println("Copy ID: "+root.get("DatabaseLabel").asString());
                }
            }
        }
        if(!inspect)pdf.save((String)args.get("out"),"garbage=compact,compress,compress-fonts");
    }
    private void scanContents(PDFObject page,boolean remove,boolean tag,int index){
        PDFObject c=page.get("Contents"),res=page.getInheritable("Resources");
        int left=0;
        if(tag)for(Object i:(List<?>)args.get("counts")){if(((Number)i).intValue()==index)left++;}
        for(int n=c.isArray()?c.size()-1:0;n>=0;n--){
            PDFObject stream=c.isArray()?c.get(n):c;
            if(!stream.isStream())continue;
            boolean marked="Watermark".equals(name(stream,"Subtype"))||"Watermark".equals(name(stream,"DatabaseRole"));
            if(!marked && stream.get("Length").asInteger()<1048576){
                String text=new String(stream.readStream(),StandardCharsets.ISO_8859_1);
                if(!tag && (text.contains("/Artifact")||text.contains("/OC")||text.contains("/Watermark"))){
                    WatermarkContent blocks=new WatermarkContent(text,res);
                    int count=blocks.scan();
                    if(count>0){
                        marks+=count;
                        if(remove){
                            Buffer buffer=new Buffer();
                            try{
                                buffer.writeBytes(blocks.cleaned().getBytes(StandardCharsets.ISO_8859_1));
                                PDFObject edited=pdf.addStream(buffer,null);
                                if(c.isArray())c.put(n,edited);else page.put("Contents",edited);
                            }finally{buffer.destroy();}
                        }
                        continue;
                    }
                }
                Matcher m=STAMP.matcher(text.trim());
                if(m.matches()){
                    if(tag&&left>0){stream.put("DatabaseRole",pdf.newName("Watermark"));left--;continue;}
                    PDFObject opacity=res.get("ExtGState").get(m.group(1)).get("ca");
                    if(opacity.isNumber()&&opacity.asFloat()<0.999f)marked=true;
                }
            }
            if(marked){
                marks++;
                if(remove){if(c.isArray())c.delete(n);else page.delete("Contents");}
            }
        }
    }
    private PDFObject searchFont(){
        if(hiddenFont!=null)return hiddenFont;
        PDFObject type0=pdf.newDictionary(),cid=pdf.newDictionary(),info=pdf.newDictionary(),fonts=pdf.newArray();
        info.put("Registry",pdf.newString("Adobe"));info.put("Ordering",pdf.newString("Identity"));info.put("Supplement",0);
        cid.put("Type",pdf.newName("Font"));cid.put("Subtype",pdf.newName("CIDFontType2"));
        cid.put("BaseFont",pdf.newName("Arial"));cid.put("CIDSystemInfo",info);cid.put("DW",1000);
        // A descriptor is required even for invisible text. Without it some
        // readers fall back to a single-byte font for the two-byte CIDs.
        PDFObject descriptor=pdf.newDictionary(),bbox=pdf.newArray();
        descriptor.put("Type",pdf.newName("FontDescriptor"));
        descriptor.put("FontName",pdf.newName("Arial"));
        descriptor.put("Flags",4);
        bbox.put(0,0);bbox.put(1,-200);bbox.put(2,1000);bbox.put(3,800);
        descriptor.put("FontBBox",bbox);descriptor.put("Ascent",800);
        descriptor.put("Descent",-200);descriptor.put("CapHeight",700);
        descriptor.put("ItalicAngle",0);descriptor.put("StemV",80);
        PDFObject fontInfo=pdf.createObject();fontInfo.writeObject(descriptor);
        cid.put("FontDescriptor",fontInfo);
        cid.put("CIDToGIDMap",pdf.newName("Identity"));
        fonts.put(0,cid);
        type0.put("Type",pdf.newName("Font"));type0.put("Subtype",pdf.newName("Type0"));
        type0.put("Encoding",pdf.newName("Identity-H"));type0.put("BaseFont",pdf.newName("Arial"));type0.put("DescendantFonts",fonts);
        type0.put("ToUnicode",pdf.addStream("/CIDInit /ProcSet findresource begin 12 dict begin begincmap /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def /CMapName /DatabaseUnicode def /CMapType 2 def 1 begincodespacerange <0000> <FFFF> endcodespacerange 1 beginbfrange <0000> <FFFF> <0000> endbfrange endcmap CMapName currentdict /CMap defineresource pop end end\n"));
        hiddenFont=pdf.createObject();hiddenFont.writeObject(type0);return hiddenFont;
    }
    private static float number(List<?> row,int i){return ((Number)row.get(i)).floatValue();}
    private void textLayer(boolean replace)throws IOException{
        for(Object obj:(List<?>)args.get("pages")){
            Map<?,?> data=(Map<?,?>)obj;
            PDFPage page=(PDFPage)pdf.loadPage(((Number)data.get("page")).intValue());
            try{
                Rect bounds=page.getBounds();float w=bounds.x1-bounds.x0,h=bounds.y1-bounds.y0;
                List<?> rows=(List<?>)data.get("lines");
                if(replace){
                    PDFAnnotation[] notes=page.getAnnotations();
                    if(notes!=null) for(PDFAnnotation annotation:notes){
                        if(annotation.getType()==PDFAnnotation.TYPE_REDACT)throw new IOException("Unapplied redaction");
                    }
                    for(Object o:rows){
                        List<?> line=(List<?>)o;
                        float top=number(line,1)*h,bottom=number(line,3)*h,inset=(bottom-top)*.24f;
                        PDFAnnotation a=page.createAnnotation(PDFAnnotation.TYPE_REDACT);
                        a.setRect(new Rect(number(line,0)*w,top+inset,number(line,2)*w,bottom-inset));a.update();
                    }
                    page.applyRedactions(false,PDFPage.REDACT_IMAGE_NONE,PDFPage.REDACT_LINE_ART_NONE,PDFPage.REDACT_TEXT_REMOVE);
                }
                PDFObject dict=page.getObject(),resources=dict.getInheritable("Resources");
                if(!resources.isDictionary()){dict.put("Resources",pdf.newDictionary());resources=dict.get("Resources");}
                if(!resources.get("Font").isDictionary())resources.put("Font",pdf.newDictionary());
                PDFObject font=searchFont();String key="DbOcr"+font.asIndirect();
                resources.get("Font").put(key,font);
                Matrix m=page.getTransform().invert();
                StringBuilder s=new StringBuilder(String.format(Locale.US,"q %.6f %.6f %.6f %.6f %.6f %.6f cm\n",m.a,m.b,m.c,m.d,m.e,m.f));
                for(Object o:rows){
                    List<?> l=(List<?>)o;String text=(String)l.get(4);
                    float x=number(l,0)*w,y=number(l,1)*h,width=number(l,2)*w-x,height=number(l,3)*h-y;
                    if(text.isEmpty()||width<=0||height<=0)continue;
                    if(replace&&l.size()>5){
                        Image image=new Image((String)l.get(5));
                        if(!resources.get("XObject").isDictionary())resources.put("XObject",pdf.newDictionary());
                        PDFObject picture=pdf.addImage(image);image.destroy();
                        String label="DbReplacement"+picture.asIndirect();
                        resources.get("XObject").put(label,picture);
                        s.append(String.format(Locale.US,"q %.4f 0 0 %.4f %.4f %.4f cm /%s Do Q\n",width,-height,x,y+height,label));
                    }
                    s.append(String.format(Locale.US,"BT /%s 1 Tf 3 Tr %.5f 0 0 %.5f %.5f %.5f Tm <",key,width/text.length(),-height*.88f,x,y+height*.82f));
                    for(int i=0;i<text.length();i++){
                        int v=text.charAt(i);
                        s.append(Integer.toHexString(0x10000+v).substring(1));
                    }
                    s.append("> Tj ET\n");
                }
                PDFObject contents=dict.get("Contents"),next=pdf.newArray();
                next.put(0,pdf.addStream("q\n"));
                if(contents.isArray()){for(int n=0;n<contents.size();n++)next.put(next.size(),contents.get(n));}
                else if(contents.isStream())next.put(next.size(),contents);
                next.put(next.size(),pdf.addStream("\nQ\n"+s+"Q\n"));dict.put("Contents",next);
            }finally{page.destroy();}
        }
    }
}
