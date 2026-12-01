package com.fretroom.practice;

import android.content.Context;
import android.util.AtomicFile;
import java.nio.charset.StandardCharsets;
import org.json.*;
import java.io.*;
import java.nio.*;
import java.util.*;

/** Private WAV takes. Finalization is recoverable after process death; no automatic pruning. */
final class RecordingStore {
    final File directory;
    RecordingStore(Context context){directory=new File(context.getFilesDir(),"recordings");directory.mkdirs();}
    File create(){return new File(directory,"take-"+System.currentTimeMillis()+"-"+UUID.randomUUID().toString().substring(0,8)+".part");}
    static byte[] header(int rate,long bytes){
        ByteBuffer b=ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN);
        b.put(new byte[]{'R','I','F','F'}).putInt((int)bytes+36).put(new byte[]{'W','A','V','E','f','m','t',' '});
        b.putInt(16).putShort((short)1).putShort((short)1).putInt(rate).putInt(rate*2).putShort((short)2).putShort((short)16);
        b.put(new byte[]{'d','a','t','a'}).putInt((int)bytes);return b.array();
    }
    File finish(File part,int rate)throws IOException{
        long bytes=(part.length()-44)/2*2;
        if(bytes<=0){part.delete();return null;}
        try(RandomAccessFile f=new RandomAccessFile(part,"rw")){f.setLength(44+bytes);f.seek(0);f.write(header(rate,bytes));f.getFD().sync();}
        File ready=new File(directory,part.getName().replace(".part",".wav"));
        if(!part.renameTo(ready))throw new IOException("Could not finalize recording");return ready;
    }
    void recover(){
        File[] parts=directory.listFiles((dir,name)->name.endsWith(".part"));if(parts==null)return;
        for(File part:parts)try{if(part.length()<44){part.delete();continue;}
            try(RandomAccessFile f=new RandomAccessFile(part,"r")){f.seek(24);int rate=Integer.reverseBytes(f.readInt());if(rate<8000||rate>96000)continue;finish(part,rate);}
        }catch(IOException ignored){}
    }
    File get(String name)throws IOException{
        if(name==null||!name.matches("take-[0-9]+-[a-f0-9]{8}\\.wav"))throw new IOException("Invalid recording");
        File f=new File(directory,name);if(!f.isFile()||!f.getCanonicalFile().getParentFile().equals(directory.getCanonicalFile()))throw new IOException("Missing recording");return f;
    }
    JSONObject info(File file)throws IOException,JSONException{
        int rate;try(RandomAccessFile f=new RandomAccessFile(file,"r")){f.seek(24);rate=Integer.reverseBytes(f.readInt());}
        return new JSONObject().put("id",file.getName()).put("created",Long.parseLong(file.getName().split("-")[1]))
            .put("duration",(file.length()-44)/(rate*2.0)).put("bytes",file.length());
    }
    JSONArray list(){
        JSONArray list=new JSONArray();File[] files=directory.listFiles((d,n)->n.endsWith(".wav"));if(files==null)return list;
        Arrays.sort(files,(a,b)->b.getName().compareTo(a.getName()));
        for(File f:files)try{list.put(info(f));}catch(Exception ignored){}return list;
    }
    private AtomicFile reviewFile(String id, String teacher) throws IOException {
        File take = get(id);
        if (teacher == null || !teacher.matches("jun|maya|theo|sora")) {
            throw new IOException("Unknown teacher");
        }
        return new AtomicFile(new File(directory, take.getName() + "." + teacher + ".json"));
    }

    synchronized String readReview(String id, String teacher) {
        try {
            return new String(reviewFile(id, teacher).readFully(), StandardCharsets.UTF_8);
        } catch (IOException error) {
            return "";
        }
    }

    synchronized boolean saveReview(String id, String teacher, JSONObject result) {
        // Keep the fields used for playback and teaching. The model's raw note
        // arrays and waveform are unnecessary for reopening feedback.
        try {
            JSONObject review = new JSONObject(result, new String[]{"status", "recording"});
            for (String field : new String[]{"summary", "coach", "moments"}) {
                review.put(field, result.get(field));
            }
            JSONObject melody = result.getJSONObject("melody");
            review.put("melody", new JSONObject(melody, new String[]{"status", "transposition_semitones", "matched_notes", "reference_notes"}));
            JSONObject timing = result.optJSONObject("timing");
            if (timing != null) review.put("timing", new JSONObject(timing, new String[]{"estimated_bpm", "typical_gap_ms"}));

            AtomicFile destination = reviewFile(id, teacher);
            FileOutputStream stream = destination.startWrite();
            try {
                stream.write(review.toString().getBytes(StandardCharsets.UTF_8));
                destination.finishWrite(stream);
            } catch (IOException error) {
                destination.failWrite(stream);
                throw error;
            }
            return true;
        } catch (IOException | JSONException error) {
            return false;
        }
    }

    byte[] opening(File file)throws IOException{
        try(RandomAccessFile in=new RandomAccessFile(file,"r")){
            in.seek(24);int rate=Integer.reverseBytes(in.readInt());int bytes=(int)Math.min(file.length()-44,rate*2L*30);
            ByteArrayOutputStream out=new ByteArrayOutputStream(bytes+44);out.write(header(rate,bytes));
            in.seek(44);byte[] chunk=new byte[8192];int left=bytes;
            while(left>0){int n=in.read(chunk,0,Math.min(left,chunk.length));if(n<0)throw new EOFException();out.write(chunk,0,n);left-=n;}
            return out.toByteArray();
        }
    }
}
