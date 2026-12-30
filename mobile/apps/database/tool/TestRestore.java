package app.database.vault;

import java.util.Arrays;

/** Run the shipped weights through a real CPU session. */
public final class TestRestore {
    public static void main(String[] args)throws Exception{
        int w=160,h=160;
        byte[] rgb=new byte[3*w*h];
        Arrays.fill(rgb,(byte)255);
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            int k=3*(y*w+x);
            if((x/8)%2==0)Arrays.fill(rgb,k,k+3,(byte)185);
            if(y%23<3)Arrays.fill(rgb,k,k+3,(byte)42);
        }
        byte[] before=rgb.clone();
        double angle=Math.toRadians(25),c=Math.cos(angle),s=Math.sin(angle);
        try(WatermarkRestore model=new WatermarkRestore(args[0])){
            assert model.apply(rgb,w,h,80,80,56,20,angle);
        }
        int improved=0;
        for(int i=0;i<w*h;i++){
            double dx=i%w+.5-80,dy=i/w+.5-80;
            boolean inside=Math.abs(dx*c+dy*s)<=56 && Math.abs(dy*c-dx*s)<=20;
            for(int j=i*3;j<i*3+3;j++){
                if(!inside || before[j]==42)assert rgb[j]==before[j];
                else if((rgb[j]&255)>(before[j]&255))improved++;
            }
        }
        assert improved>100;
        System.out.println("Restore brightened selected pixels and preserved dark and outside pixels.");
    }
}
