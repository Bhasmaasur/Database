package app.database.vault;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;

public final class DocumentHost {
    static Context context;
    public static void init(Activity a){context=a.getApplicationContext();
        if(android.os.Build.VERSION.SDK_INT>=35) {
            android.view.View decor=a.getWindow().getDecorView();
            decor.post(()->boost(decor));
            decor.addOnAttachStateChangeListener(new android.view.View.OnAttachStateChangeListener(){
                public void onViewDetachedFromWindow(android.view.View v){}
                public void onViewAttachedToWindow(android.view.View v){ v.post(()->boost(v)); }
            });
        }}

    // Android 15+ adaptive refresh voting supplements the existing 144 Hz
    // window and Surface requests, including after a display change.
    @android.annotation.TargetApi(35)
    static void boost(android.view.View v){
        try{
            android.view.Display d=v.getDisplay();
            if(d==null)return;
            android.view.Display.Mode active=d.getMode();
            float rate=active.getRefreshRate();
            for(android.view.Display.Mode m:d.getSupportedModes()){
                if(m.getPhysicalHeight()==active.getPhysicalHeight() && m.getPhysicalWidth()==active.getPhysicalWidth())
                    rate=Math.max(rate,m.getRefreshRate());
            }
            float target=Math.min(144f,rate);
            v.setRequestedFrameRate(target);
            android.view.View content=v.findViewById(android.R.id.content);
            if(content!=null)content.setRequestedFrameRate(target);
        }catch(RuntimeException unsupported){ /* Keep the system-selected rate. */ }
    }

    public static Intent importIntent(Intent intent) {
        if(intent!=null && Intent.ACTION_VIEW.equals(intent.getAction()) && intent.getData()!=null && "content".equals(intent.getData().getScheme())){
            return new Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM,intent.getData());
        }
        return intent;
    }

}
