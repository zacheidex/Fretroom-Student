package com.fretroom.practice;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/** Streaming pluck timing. No network, Android dependencies, pitch or finger claims. */
public final class PulseAnalyzer {
    public interface Listener { void update(Frame frame); }
    public static final class Frame {
        public double seconds, rms, peak, sincePluck, gapMs, tempo, spreadMs, lastHit, overallTempo, overallSpread;
        public int count, intervals, longGaps;
        public boolean onset, ready;
    }
    private static final int WINDOW=1024, HOP=128;
    private final Listener listener;
    private final int stride, subdivision;
    private final double rate, targetGap, ignoreUntil, calibrationEnd, flatnessLimit, spectralFloor, confirmationWindow;
    private final double[] ring=new double[WINDOW], hann=new double[WINDOW];
    private final double[] real=new double[WINDOW], imag=new double[WINDOW], previousSpectrum=new double[WINDOW/2];
    private final double[] fluxHistory=new double[64];
    private final List<Double> hits=new ArrayList<>();
    private final double[][] logFrames;
    private final List<Double> novelty=new ArrayList<>();
    private int frameIndex;
    private int activeFrames, tonalFrames;
    private int decimationCount, position, total, hop, historyCount, historyIndex;
    private double decimationSum, hopEnergy, hopPeak, noise=.0002, lastHit=-100, priorFlux, beforeFlux, priorTime;
    private double candidateTime = Double.NEGATIVE_INFINITY;
    private double priorThreshold=.02, priorLevel, priorFlatness, lastSend=-1;
    public PulseAnalyzer(int sampleRate,int bpm,int subdivision,double ignoreUntil,Listener listener) {
        this(sampleRate, bpm, subdivision, ignoreUntil, false, listener);
    }
    public PulseAnalyzer(int sampleRate,int bpm,int subdivision,double ignoreUntil,boolean clickFiltered,Listener listener) {
        this(sampleRate,bpm,subdivision,ignoreUntil,clickFiltered,false,listener);
    }
    public PulseAnalyzer(int sampleRate,int bpm,int subdivision,double ignoreUntil,boolean clickFiltered,boolean metal,Listener listener) {
        // Notching the click also reduces the flatness of broadband room noise.
        // Use a stricter tonality check for this filtered input.
        logFrames=ignoreUntil==0 ? new double[3][WINDOW/2+1] : null;
        flatnessLimit = clickFiltered ? .001 : metal ? .30 : .025;
        // Frequency compression otherwise magnifies faint residual click echoes
        // during the sustain of a guitar note.
        spectralFloor = clickFiltered ? WINDOW * .00015 : 0;
        confirmationWindow = clickFiltered ? .032 : metal ? .070 : 0;
        stride=Math.max(1,Math.round(sampleRate/16000f));rate=sampleRate/(double)stride;
        this.subdivision=subdivision;targetGap=60.0/bpm/subdivision;this.listener=listener;
        calibrationEnd = clickFiltered ? TremoloMetronome.CALIBRATION_SECONDS : ignoreUntil;
        // The analysis window straddles the first scored downbeat. Keep its
        // attack even when the estimated window center falls just before it.
        this.ignoreUntil = clickFiltered ? ignoreUntil - WINDOW / (2 * rate) : ignoreUntil;
        for(int i=0;i<WINDOW;i++)hann[i]=.5-.5*Math.cos(2*Math.PI*i/(WINDOW-1));
    }
    public void accept(short[] input,int length) {
        for(int i=0;i<length;i++) {
            decimationSum+=input[i]/32768.0;
            if(++decimationCount<stride)continue;
            double value=decimationSum/stride;decimationCount=0;decimationSum=0;
            ring[position]=value;position=(position+1)%WINDOW;total++;hop++;
            hopEnergy+=value*value;hopPeak=Math.max(hopPeak,Math.abs(value));
            if(hop==HOP){if(total>=WINDOW)analyze();hop=0;hopEnergy=0;hopPeak=0;}
        }
    }
    private void analyze() {
        double seconds=total/rate, level=Math.sqrt(hopEnergy/HOP);
        if(seconds<calibrationEnd)noise=.96*noise+.04*level;
        if(level<noise)noise=.98*noise+.02*level;
        for(int i=0;i<WINDOW;i++){real[i]=ring[(position+i)%WINDOW]*hann[i];imag[i]=0;}
        fft(real,imag);
        double[] logs=logFrames==null?null:logFrames[frameIndex%3];
        double[] past=logFrames==null?null:logFrames[(frameIndex+1)%3];
        double noveltySum=0;
        double flux=0,energy=0,powerSum=0,logPower=0;int bins=0;
        for(int i=1;i<WINDOW/2;i++) {
            double hz=i*rate/WINDOW;
            if(hz<65||hz>5000)continue;
            // Compression keeps a quiet treble pluck visible over a ringing bass.
            double power=real[i]*real[i]+imag[i]*imag[i];
            if(logs!=null){
                logs[i]=Math.log1p(2*Math.sqrt(power));
                noveltySum+=Math.max(0,logs[i]-Math.max(past[i-1],Math.max(past[i],past[i+1])));
            }
            powerSum+=power;logPower+=Math.log(Math.max(1e-18,power));bins++;
            double magnitude=Math.sqrt(Math.max(0, Math.sqrt(power) - spectralFloor));
            flux+=Math.max(0,magnitude-previousSpectrum[i]);energy+=magnitude;
            previousSpectrum[i]=magnitude;
        }
        if(logs!=null && frameIndex>=2)novelty.add(noveltySum/Math.max(1,bins));
        frameIndex++;
        flux/=Math.max(energy,1e-9);
        double flatness=Math.exp(logPower/Math.max(1,bins))/Math.max(1e-18,powerSum/Math.max(1,bins));
        if(level>.001){activeFrames++;if(flatness<.27)tonalFrames++;}
        double[] history=Arrays.copyOf(fluxHistory,historyCount);
        double median=median(history),mad=0;
        if(history.length>0){for(int i=0;i<history.length;i++)history[i]=Math.abs(history[i]-median);mad=median(history);}
        double threshold=Math.max(.06,median+3.2*Math.max(.002,mad));
        // Reject broadband transients even when a steady hum supplies tonal energy.
        // The 75 ms refractory interval is physical, not derived from the target tempo.
        boolean loudEnough = priorLevel > Math.max(.0008, noise * 2.4);
        if (priorFlux > beforeFlux && priorFlux >= flux && priorFlux > priorThreshold
                && loudEnough && priorTime >= ignoreUntil && priorTime - lastHit > .075) {
            candidateTime = priorTime;
        }
        // The initial attack can be noisy before the string settles into pitch.
        // Keep the original onset time once the following frames confirm tonality.
        boolean onset = priorTime - candidateTime <= confirmationWindow && loudEnough && priorFlatness < flatnessLimit;
        if (onset) {
            lastHit = candidateTime;
            hits.add(lastHit);
            candidateTime = Double.NEGATIVE_INFINITY;
        }
        fluxHistory[historyIndex]=flux;historyIndex=(historyIndex+1)%fluxHistory.length;historyCount=Math.min(historyCount+1,fluxHistory.length);
        if(onset||seconds-lastSend>=.05){
            Frame frame=snapshot(seconds);frame.onset=onset;frame.rms=level;frame.peak=hopPeak;
            listener.update(frame);lastSend=seconds;
        }
        beforeFlux=priorFlux;priorFlux=flux;priorTime=seconds-WINDOW/(2*rate);priorThreshold=threshold;priorLevel=level;priorFlatness=flatness;
    }
    public Frame snapshot(double seconds) {
        Frame f=new Frame();f.seconds=seconds;f.count=hits.size();f.lastHit=lastHit;f.sincePluck=seconds-lastHit;
        int count=Math.min(12,hits.size()-1);f.intervals=Math.max(0,count);
        if(count>0){
            double[] gaps=new double[count];for(int i=0;i<count;i++){int j=hits.size()-1-i;gaps[i]=hits.get(j)-hits.get(j-1);}
            f.gapMs=gaps[0]*1000;double typical=median(gaps);f.tempo=60/typical/subdivision;
            double spread=0;for(double gap:gaps)spread+=Math.abs(gap-typical);f.spreadMs=spread/count*1000;
            f.ready=count>=7&&f.sincePluck<Math.max(2,targetGap*4);
            double[] all=new double[hits.size()-1];
            for(int i=0;i<all.length;i++){all[i]=hits.get(i+1)-hits.get(i);if(all[i]>targetGap*1.8)f.longGaps++;}
            double center=median(all);f.overallTempo=60/center/subdivision;
            for(double gap:all)f.overallSpread+=Math.abs(gap-center)*1000/all.length;
        }
        return f;
    }
    public List<Double> novelty(){return novelty;}
    public double noveltyStart(){return (WINDOW/2+2*HOP)/rate;}
    public double noveltyStep(){return HOP/rate;}
    public double tonalFraction(){return tonalFrames/(double)Math.max(1,activeFrames);}
    public List<Double> hitTimes(){return new ArrayList<>(hits);}
    private static double median(double[] values){
        if(values.length==0)return 0;double[] copy=values.clone();Arrays.sort(copy);int n=copy.length;
        return (copy[(n-1)/2]+copy[n/2])/2;
    }
    private static void fft(double[] real,double[] imag){
        int n=real.length;
        for(int i=1,j=0;i<n;i++){int bit=n>>1;for(; (j&bit)!=0;bit>>=1)j^=bit;j^=bit;if(i<j){double x=real[i];real[i]=real[j];real[j]=x;}}
        for(int length=2;length<=n;length<<=1){
            double angle=-2*Math.PI/length,wr=Math.cos(angle),wi=Math.sin(angle);
            for(int start=0;start<n;start+=length){double ur=1,ui=0;
                for(int j=0;j<length/2;j++){
                    int a=start+j,b=a+length/2;double vr=real[b]*ur-imag[b]*ui,vi=real[b]*ui+imag[b]*ur;
                    real[b]=real[a]-vr;imag[b]=imag[a]-vi;real[a]+=vr;imag[a]+=vi;
                    double next=ur*wr-ui*wi;ui=ur*wi+ui*wr;ur=next;
                }
            }
        }
    }
}
