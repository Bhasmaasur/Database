package app.database.vault;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Map;

/** Reuse compressed samples. Runs on the document worker, never the UI thread. */
public final class MediaClip {
    private MediaClip() {}
    public static boolean handle(String tool,Map<?,?> args) throws IOException {
        if("scanLight".equals(tool)){ScanLight.run(args);return true;}
        if("local.recognize".equals(tool)){NeuralReader.run(args);return true;}
        if(tool.startsWith("local.")){LocalPdf.run(tool.substring(6),args);return true;}
        if(tool.startsWith("voice.")){Voice.run(tool.substring(6),args);return true;}
        if(!"trimMedia".equals(tool)) return false;
        File input=new File((String)args.get("path"));
        File target=new File((String)args.get("out"));
        long start=((Number)args.get("start")).longValue();
        long end=((Number)args.get("end")).longValue();
        if(start<0 || end<=start || target.exists() || !input.isFile())throw new IOException("Invalid clip range");
        MediaExtractor extractor=new MediaExtractor();
        boolean complete=false;
        try {
            extractor.setDataSource(input.getPath());
            if(target.getName().endsWith(".mp3"))mp3(extractor,target,start,end);
            else mp4(extractor,target,start,end,Boolean.TRUE.equals(args.get("mute")),Boolean.TRUE.equals(args.get("audioOnly")));
            complete=true;
            return true;
        } finally {
            extractor.release();
            if(!complete)target.delete();
        }
    }
    private static void mp3(MediaExtractor ex,File target,long start,long end) throws IOException {
        int audio=-1;
        for(int i=0;i<ex.getTrackCount();i++){
            if("audio/mpeg".equals(ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME))){audio=i;break;}
        }
        if(audio<0)throw new IOException("Expected MP3 audio");
        ex.selectTrack(audio);
        ex.seekTo(start,MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
        ByteBuffer bytes=ByteBuffer.allocate(256*1024);
        try(FileOutputStream stream=new FileOutputStream(target)){
            while(ex.getSampleTime()>=0 && ex.getSampleTime()<end){
                if(ex.getSampleTime()>=start){
                    int size=ex.readSampleData(bytes,0);
                    if(size<=0)break;
                    stream.write(bytes.array(),0,size);
                }
                if(!ex.advance())break;
            }
        }
        if(target.length()==0)throw new IOException("Empty clip");
    }
    private static void mp4(MediaExtractor ex,File target,long start,long end,boolean mute,boolean audioOnly) throws IOException {
        MediaMuxer mux=new MediaMuxer(target.getPath(),MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
        HashMap<Integer,Integer> tracks=new HashMap<>();
        int video=-1,audio=-1;
        try {
            for(int i=0;i<ex.getTrackCount();i++){
                MediaFormat f=ex.getTrackFormat(i);
                String type=f.getString(MediaFormat.KEY_MIME);
                if(type==null)continue;
                if(!audioOnly && video<0 && type.startsWith("video/")){
                    video=i;
                    if(f.containsKey(MediaFormat.KEY_ROTATION))mux.setOrientationHint(f.getInteger(MediaFormat.KEY_ROTATION));
                }else if(!mute && audio<0 && type.startsWith("audio/")){
                    audio=i;
                }else continue;
                tracks.put(i,mux.addTrack(f));
                ex.selectTrack(i);
            }
            if((audioOnly && audio<0)||(!audioOnly && video<0))throw new IOException("Track unavailable");
            mux.start();
            ex.seekTo(start,MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
            ByteBuffer data=ByteBuffer.allocateDirect(12*1024*1024);
            MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
            long base=-1;
            boolean wrote=false;
            while(ex.getSampleTrackIndex()>=0){
                long time=ex.getSampleTime();
                if(time<0 || time>=end)break;
                int track=ex.getSampleTrackIndex();
                int flags=ex.getSampleFlags();
                boolean sync=(flags&MediaExtractor.SAMPLE_FLAG_SYNC)!=0;
                if(base<0 && (video<0 ? time>=start : track==video && sync))base=time;
                if(base>=0 && time>=base){
                    if((flags&MediaExtractor.SAMPLE_FLAG_ENCRYPTED)!=0)throw new IOException("Protected media");
                    data.clear();
                    int size=ex.readSampleData(data,0);
                    if(size<0)break;
                    info.set(0,size,time-base,sync?MediaCodec.BUFFER_FLAG_KEY_FRAME:0);
                    mux.writeSampleData(tracks.get(track),data,info);
                    wrote=true;
                }
                if(!ex.advance())break;
            }
            if(!wrote)throw new IOException("Empty clip");
            mux.stop();
        } finally {mux.release();}
    }
}
