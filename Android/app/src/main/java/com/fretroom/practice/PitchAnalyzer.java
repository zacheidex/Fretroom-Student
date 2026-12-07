package com.fretroom.practice;

import java.util.Arrays;

/** YIN pitch estimation for one sustained string. No target note is used in detection. */
public final class PitchAnalyzer {
    public interface Listener { void update(double hz, double clarity, double rms); }
    private final Listener listener;
    private final int stride;
    private final double rate;
    private final double[] ring=new double[2048], window=new double[2048], difference;
    private int position,total,hop,decimationCount;
    private double decimationSum;
    private final int upperHz;
    public PitchAnalyzer(int sampleRate,Listener listener){this(sampleRate,440,listener);}
    public PitchAnalyzer(int sampleRate,int upperHz,Listener listener){
        this.upperHz=upperHz;
        this.listener=listener;stride=Math.max(1,Math.round(sampleRate/12000f));rate=sampleRate/(double)stride;
        difference=new double[(int)(rate/60)+2];
    }
    public void accept(short[] pcm,int length){
        for(int i=0;i<length;i++){
            decimationSum+=pcm[i]/32768.0;
            if(++decimationCount<stride)continue;
            ring[position]=decimationSum/stride;position=(position+1)%ring.length;
            decimationSum=0;decimationCount=0;total++;hop++;
            if(total>=ring.length&&hop>=rate*.08){hop=0;analyze();}
        }
    }
    private void analyze(){
        double mean=0;for(double x:ring)mean+=x/ring.length;
        double energy=0;
        for(int i=0;i<window.length;i++){window[i]=ring[(position+i)%ring.length]-mean;energy+=window[i]*window[i];}
        double rms=Math.sqrt(energy/window.length);
        if(rms<.0015){listener.update(0,0,rms);return;}
        Arrays.fill(difference,0);double sum=0;
        int min=(int)(rate/upperHz),max=difference.length-2;
        for(int tau=1;tau<=max;tau++){
            double d=0;for(int i=0;i<1024;i++){double delta=window[i]-window[i+tau];d+=delta*delta;}
            sum+=d;difference[tau]=sum>1e-12?d*tau/sum:1;
        }
        int chosen=0;
        for(int tau=min;tau<max-1;tau++){
            if(difference[tau]<.15){while(tau+1<max&&difference[tau+1]<difference[tau])tau++;chosen=tau;break;}
        }
        if(chosen==0){listener.update(0,0,rms);return;}
        double a=difference[chosen-1],b=difference[chosen],c=difference[chosen+1];
        double denominator=a-2*b+c,offset=Math.abs(denominator)>1e-12?.5*(a-c)/denominator:0;
        double hz=rate/(chosen+Math.max(-.5,Math.min(.5,offset)));
        listener.update(hz,1-b,rms);
    }
}
