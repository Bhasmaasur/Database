package app.database.vault;

import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtException;
import ai.onnxruntime.OrtSession;
import java.io.IOException;
import java.nio.FloatBuffer;
import java.util.Collections;

/** Offline FODUU U-Net for explicitly selected, translucent marks on paper.
 * The session belongs to one eraser job, and is opened only for Restore boxes.
 */
final class WatermarkRestore implements AutoCloseable {
    static final int MODE=10;
    private static final int SIDE=128, PAD=12, CORE=SIDE-2*PAD, PLANE=SIDE*SIDE;
    private final String path;
    private OrtSession session;

    WatermarkRestore(String path){this.path=path;}

    private FloatBuffer infer(float[] input) throws OrtException {
        OrtEnvironment env=OrtEnvironment.getEnvironment();
        if(session==null){
            try(OrtSession.SessionOptions options=new OrtSession.SessionOptions()){
                options.setIntraOpNumThreads(2);
                options.setInterOpNumThreads(1);
                options.setCPUArenaAllocator(false);
                options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT);
                session=env.createSession(path,options);
            }
        }
        try(OnnxTensor tensor=OnnxTensor.createTensor(env,FloatBuffer.wrap(input),new long[]{1,3,SIDE,SIDE});
            OrtSession.Result result=session.run(Collections.singletonMap("rgb",tensor))){
            // getFloatBuffer copies the result, so it survives closing the native tensor.
            return ((OnnxTensor)result.get(0)).getFloatBuffer();
        }
    }

    boolean apply(byte[] data,int w,int h,double cx,double cy,double hw,double hh,double angle)
            throws IOException {
        if(path==null)throw new IOException("Restore model is missing");
        double c=Math.cos(angle),s=Math.sin(angle);
        double ex=Math.abs(c)*hw+Math.abs(s)*hh,ey=Math.abs(s)*hw+Math.abs(c)*hh;
        int left=Math.max(0,(int)Math.floor(cx-ex)),right=Math.min(w,(int)Math.ceil(cx+ex));
        int top=Math.max(0,(int)Math.floor(cy-ey)),bottom=Math.min(h,(int)Math.ceil(cy+ey));
        // Up to four cores per dimension. Read each tile with extra context
        // from the untouched input, then write only within the rotated box.
        int step=Math.max(1,(int)Math.ceil(Math.max(right-left,bottom-top)/(4.0*CORE)));
        int core=CORE*step;
        byte[] source=data.clone();
        float[] input=new float[PLANE*3];
        boolean changed=false;
        for(int ty=top;ty<bottom;ty+=core)for(int tx=left;tx<right;tx+=core){
            for(int j=0;j<SIDE;j++){
                int y=Math.min(h-1,Math.max(0,ty+(j-PAD)*step+step/2));
                for(int i=0;i<SIDE;i++){
                    int x=Math.min(w-1,Math.max(0,tx+(i-PAD)*step+step/2));
                    for(int k=0;k<3;k++)
                        input[k*PLANE+j*SIDE+i]=(source[3*(y*w+x)+k]&255)/255f;
                }
            }
            FloatBuffer result;
            try{
                result=infer(input);
            }catch(OrtException|LinkageError error){
                throw new IOException("Could not run the offline Restore model",error);
            }
            for(int y=ty;y<Math.min(bottom,ty+core);y++)for(int x=tx;x<Math.min(right,tx+core);x++){
                double dx=x+.5-cx,dy=y+.5-cy;
                if(Math.abs(dx*c+dy*s)>hw||Math.abs(dy*c-dx*s)>hh)continue;
                int p=3*(y*w+x),r=source[p]&255,g=source[p+1]&255,b=source[p+2]&255;
                int lo=Math.min(r,Math.min(g,b)), hi=Math.max(r,Math.max(g,b));
                // Do not redraw dark type, saturated artwork or blank paper.
                if(lo<=105||hi-lo>=110||lo>=249)continue;
                int i=((y-ty)/step+PAD)*SIDE+(x-tx)/step+PAD;
                float red=result.get(i),green=result.get(i+PLANE),blue=result.get(i+2*PLANE);
                if(!(Math.min(red,Math.min(green,blue))*255>lo+6))continue;
                data[p]=brighten(r,red);
                data[p+1]=brighten(g,green);
                data[p+2]=brighten(b,blue);
                changed=true;
            }
        }
        return changed;
    }

    private static byte brighten(int original,float estimate){
        return (byte)Math.max(original,Math.min(255,Math.round(estimate*255)));
    }

    @Override public void close() throws IOException {
        if(session!=null)try{session.close();}catch(OrtException error){throw new IOException(error);}
    }
}
