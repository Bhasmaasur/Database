package app.database.vault;

import android.media.MediaFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.AudioFormat;
import java.io.*;
import java.nio.*;
import java.util.*;
import java.util.zip.*;

public final class Voice {
    public static void run(String op,Map<?,?> args) throws IOException {
        File out=new File((String)args.get("out"));
        if(!"decode".equals(op))throw new IOException("Unknown operation");
        install(new File((String)args.get("model")));
        decode((String)args.get("path"),out);
    }
    private static synchronized void install(File directory)throws IOException{
        if(new File(directory,"am/final.mdl").isFile())return;
        File tmp=new File(directory.getParentFile(),"install-voice");
        tmp.mkdirs();
        byte[] b=new byte[65536];
        try(ZipInputStream zip=new ZipInputStream(new BufferedInputStream(DocumentHost.context.getAssets().open("speech.zip")))){
            ZipEntry e;
            while((e=zip.getNextEntry())!=null){
                if(e.isDirectory())continue;
                String name=e.getName();
                File dest=new File(tmp,name.substring(name.indexOf('/')+1));
                if(!dest.getCanonicalPath().startsWith(tmp.getCanonicalPath()+File.separator))throw new IOException("Invalid speech data");
                dest.getParentFile().mkdirs();
                try(FileOutputStream file=new FileOutputStream(dest)){
                    int n;while((n=zip.read(b))>0)file.write(b,0,n);
                }
            }
        }
        if(!new File(tmp,"am/final.mdl").isFile()||!tmp.renameTo(directory))throw new IOException("Could not install speech data");
    }

    private static void decode(String path,File out)throws IOException{
        MediaExtractor extractor=new MediaExtractor();
        MediaCodec codec=null;
        try(BufferedOutputStream stream=new BufferedOutputStream(new FileOutputStream(out),65536)){
            extractor.setDataSource(path);
            MediaFormat input=null;
            for(int i=0;i<extractor.getTrackCount();i++){
                MediaFormat f=extractor.getTrackFormat(i);
                if(f.getString(MediaFormat.KEY_MIME).startsWith("audio/")){input=f;extractor.selectTrack(i);break;}
            }
            if(input==null)throw new IOException("No audio track");
            codec=MediaCodec.createDecoderByType(input.getString(MediaFormat.KEY_MIME));
            codec.configure(input,null,null,0);codec.start();
            MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
            int channels=input.getInteger(MediaFormat.KEY_CHANNEL_COUNT),rate=input.getInteger(MediaFormat.KEY_SAMPLE_RATE);
            boolean eof=false,floats=false;
            int phase=0,count=0,empty=0;
            while(true){
                if(!eof){
                    int idx=codec.dequeueInputBuffer(10000);
                    if(idx>=0){
                        ByteBuffer buffer=codec.getInputBuffer(idx);buffer.clear();
                        int size=extractor.readSampleData(buffer,0);
                        if(size<0){codec.queueInputBuffer(idx,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);eof=true;}
                        else{codec.queueInputBuffer(idx,0,size,extractor.getSampleTime(),0);extractor.advance();}
                    }
                }
                int idx=codec.dequeueOutputBuffer(info,10000);
                if(idx==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){
                    MediaFormat changed=codec.getOutputFormat();
                    rate=changed.getInteger(MediaFormat.KEY_SAMPLE_RATE);channels=changed.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    floats=changed.containsKey(MediaFormat.KEY_PCM_ENCODING)&&changed.getInteger(MediaFormat.KEY_PCM_ENCODING)==AudioFormat.ENCODING_PCM_FLOAT;
                }
                if(idx<0){if(++empty>1500)throw new IOException("Audio decoder stalled");continue;}
                empty=0;
                if(rate<4000||rate>384000||channels<1||channels>32)throw new IOException("Unsupported audio");
                ByteBuffer pcm=codec.getOutputBuffer(idx).order(ByteOrder.LITTLE_ENDIAN);
                pcm.position(info.offset);pcm.limit(info.offset+info.size);
                while(pcm.remaining()>=(floats?4:2)*channels){
                    int sum=0;
                    for(int ch=0;ch<channels;ch++)sum+=floats?(int)(Math.max(-1f,Math.min(1f,pcm.getFloat()))*32767):pcm.getShort();
                    int sample=sum/channels;
                    phase+=16000;
                    while(phase>=rate){
                        if(++count>16000*3600)throw new IOException("Recordings must be under one hour");
                        stream.write(sample&255);stream.write((sample>>8)&255);phase-=rate;
                    }
                }
                codec.releaseOutputBuffer(idx,false);
                if((info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0)break;
            }
        }finally{if(codec!=null)codec.release();extractor.release();}
    }
}
