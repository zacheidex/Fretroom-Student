import com.fretroom.practice.PulseAnalyzer;
import javax.sound.sampled.*;
import java.io.*;
import java.util.*;
public class PulseProbe {
 public static void main(String[] args) throws Exception {
  AudioInputStream stream=AudioSystem.getAudioInputStream(new File(args[0]));AudioFormat format=stream.getFormat();
  int rate=(int)format.getSampleRate();if(format.getChannels()!=1||format.getSampleSizeInBits()!=16)throw new Exception("Need mono PCM16");
  final PulseAnalyzer.Frame[] last=new PulseAnalyzer.Frame[1];List<Double> delivered=new ArrayList<>();
  PulseAnalyzer analyzer=new PulseAnalyzer(rate,Integer.parseInt(args[1]),Integer.parseInt(args[2]),.8,f->{last[0]=f;if(f.onset)delivered.add(f.seconds);});
  byte[] data=new byte[960];short[] pcm=new short[480];int n;long start=System.nanoTime();
  while((n=stream.read(data))>0){for(int i=0;i<n/2;i++)pcm[i]=(short)((data[i*2]&255)|(data[i*2+1]<<8));analyzer.accept(pcm,n/2);}
  PulseAnalyzer.Frame f=last[0];System.out.printf(Locale.ROOT,"{\"count\":%d,\"tempo\":%.3f,\"spreadMs\":%.3f,\"cpuMs\":%.1f,\"hits\":%s,\"delivered\":%s}%n",f.count,f.tempo,f.spreadMs,(System.nanoTime()-start)/1e6,analyzer.hitTimes(),delivered);
 }
}
