import com.fretroom.practice.PitchAnalyzer;
import javax.sound.sampled.*;
import java.io.*;
import java.util.*;
public class PitchProbe {
 public static void main(String[] args)throws Exception{
  try(AudioInputStream stream=AudioSystem.getAudioInputStream(new File(args[0]))){
   List<Double> pitches=new ArrayList<>();int[] frames={0};
   PitchAnalyzer analyzer=new PitchAnalyzer((int)stream.getFormat().getSampleRate(),(hz,clarity,rms)->{frames[0]++;if(hz>0)pitches.add(hz);});
   byte[] bytes=new byte[960];short[] pcm=new short[480];int n;
   while((n=stream.read(bytes))>0){for(int i=0;i<n/2;i++)pcm[i]=(short)((bytes[i*2]&255)|(bytes[i*2+1]<<8));analyzer.accept(pcm,n/2);}
   System.out.println("{\"frames\":"+frames[0]+",\"pitches\":"+pitches+"}");
  }
 }
}
