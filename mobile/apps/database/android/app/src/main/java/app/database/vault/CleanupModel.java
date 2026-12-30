package app.database.vault;

import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtException;
import ai.onnxruntime.OrtSession;
import java.net.URI;
import java.nio.FloatBuffer;
import java.util.*;
import java.util.regex.Pattern;

/** A session-local candidate classifier. A score is never sufficient on its
 * own: apply position, opacity and destination checks before requesting it. */
final class CleanupModel implements AutoCloseable {
    private static final float THRESHOLD=.995f;
    private static final int EDGE=1,TILT=2,PALE=4,URL=8,LINK=16;
    private static final Pattern CREDIT=Pattern.compile(
        "^(?:made|created|converted|generated|scanned|exported|printed|produced) (?:by|with|using|via) .{2,70} (?:pdf (?:editor|reader(?: and editor)?|converter|creator|scanner)|document scanner|trial version)$");
    private static final Pattern CTA=Pattern.compile(
        "^(?:join|click|subscribe|follow|download|get free|हमसे जुड़ें|चैनल से जुड़ें)\\b.{0,75}(?:@[a-z0-9_]{3,50}|(?:https?://|t\\.me/|telegram\\.me/)\\S{3,110})$");
    private static final Pattern STAMP=Pattern.compile(
        "^(?:(?:for |internal |free |unofficial |private |evaluation |draft |confidential |sample |trial |preview |demo |review |unregistered |personal |reference |use |purposes |copy |version |edition |only ){1,7}(?:copy|version|only|edition|preview|trial)|not for resale|do not distribute|नमूना प्रति|केवल अभ्यास हेतु)$");
    private static final Pattern INVITE=Pattern.compile(
        "^/(?:invite|join|join-us|join-now|joinchat|join-group|join-channel|subscribe|subscribe-now|follow-us|free-pdfs)/[a-z0-9_+-]{3,75}/?$");
    private final String path;
    private OrtSession session;
    private boolean unavailable;
    private final Map<String,float[]> cache=new LinkedHashMap<>();

    CleanupModel(String path){this.path=path;unavailable=path==null;}

    private static String normalize(String value){
        return value.toLowerCase(Locale.ROOT).replaceAll("[\\s\\u00a0]+"," ").trim();
    }

    // The feature order is shared with tool/train_cleanup.py.
    static float[] features(String value,int flags){
        String s=normalize(value).replaceAll("[0-9]","0");
        s="^"+s.substring(0,Math.min(s.length(),224))+"$";
        float[] x=new float[1536];
        for(int i=0;i<s.length();i++){
            int hash=0;
            for(int j=i;j<Math.min(i+4,s.length());j++){
                hash=(hash*257+s.charAt(j))&0x7fffffff;
                if(j>i)x[hash%1530]+=(hash&4096)!=0?1:-1;
            }
        }
        float sum=0;
        for(float f:x)sum+=f*f;
        float scale=4f/(float)Math.sqrt(Math.max(sum,1));
        for(int i=0;i<1530;i++)x[i]*=scale;
        for(int i=0;i<5;i++)x[1530+i]=(flags>>i)&1;
        x[1535]=s.length()/226f;
        return x;
    }

    private boolean accept(String value,int flags,int kind){
        if(unavailable)return false;
        String key=flags+" "+value;
        float[] scores=cache.get(key);
        if(scores==null){
            try{
                OrtEnvironment env=OrtEnvironment.getEnvironment();
                if(session==null){
                    try(OrtSession.SessionOptions options=new OrtSession.SessionOptions()){
                        options.setIntraOpNumThreads(1);
                        options.setInterOpNumThreads(1);
                        options.setCPUArenaAllocator(false);
                        session=env.createSession(path,options);
                    }
                }
                try(OnnxTensor in=OnnxTensor.createTensor(env,FloatBuffer.wrap(features(value,flags)),new long[]{1,1536});
                    OrtSession.Result result=session.run(Collections.singletonMap("features",in))){
                    scores=new float[3];
                    ((OnnxTensor)result.get(0)).getFloatBuffer().get(scores);
                }
                if(cache.size()>=256)cache.remove(cache.keySet().iterator().next());
                cache.put(key,scores);
            }catch(OrtException|RuntimeException|LinkageError failed){
                // An unavailable optional model must leave ambiguous text intact.
                unavailable=true;
                return false;
            }
        }
        return scores[kind]>=THRESHOLD;
    }

    boolean angled(String value){
        if(unavailable||value.length()>96)return false;
        String s=normalize(value);
        return STAMP.matcher(s).matches()&&accept(s,TILT|PALE,1);
    }

    boolean margin(String value,boolean linked){
        if(unavailable||value==null||value.length()>200)return false;
        String s=normalize(value);
        if(CREDIT.matcher(s).matches())return accept(s,EDGE,1);
        return CTA.matcher(s).matches()&&accept(s,EDGE|(linked?LINK:0),2);
    }

    boolean promotionUrl(String value){
        if(unavailable||value==null||value.length()>224)return false;
        try{
            URI uri=URI.create(value.trim());
            String scheme=uri.getScheme(),path=uri.getRawPath();
            if(uri.getHost()==null||uri.getUserInfo()!=null||uri.getFragment()!=null||path==null||
               !("https".equalsIgnoreCase(scheme)||"http".equalsIgnoreCase(scheme)))return false;
            return INVITE.matcher(path.toLowerCase(Locale.ROOT)).matches()&&
                accept(normalize(value),EDGE|URL|LINK,2);
        }catch(IllegalArgumentException invalid){return false;}
    }

    @Override public void close(){
        if(session!=null)try{session.close();}catch(OrtException ignored){}
    }
}
