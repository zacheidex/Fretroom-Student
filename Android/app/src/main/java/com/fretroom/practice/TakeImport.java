package com.fretroom.practice;

import android.util.Base64;
import java.io.*;

/** Stream decoded mono PCM to a private staging file. Only complete takes enter the library. */
final class TakeImport {
    private final RecordingStore recordings;
    private File pending;
    private FileOutputStream stream;
    private int left;

    TakeImport(RecordingStore recordings) {
        this.recordings=recordings;
        File[] stale=recordings.directory.listFiles((d,name)->name.startsWith("audio-import-")&&name.endsWith(".pending"));
        if(stale!=null)for(File f:stale)f.delete();
    }
    synchronized boolean begin(int rate,int samples) {
        cancel();
        if(rate<8000||rate>96000||samples<2*rate||samples>300*rate)return false;
        try {
            pending=File.createTempFile("audio-import-",".pending",recordings.directory);
            left=2*samples;
            stream=new FileOutputStream(pending);
            stream.write(RecordingStore.header(rate,left));
            return true;
        } catch(IOException e){cancel();return false;}
    }
    synchronized boolean append(String text) {
        if(stream==null||text==null||text.length()>32768)return false;
        try {
            byte[] data=Base64.decode(text,Base64.DEFAULT);
            if(data.length==0||data.length>left||(data.length&1)!=0)return false;
            stream.write(data);left-=data.length;return true;
        } catch(IOException|IllegalArgumentException e){cancel();return false;}
    }
    synchronized File finish() {
        if(stream==null||left!=0){cancel();return null;}
        try {
            stream.getFD().sync();stream.close();stream=null;
            File result=new File(recordings.directory,recordings.create().getName().replace(".part",".wav"));
            if(!pending.renameTo(result))throw new IOException();
            pending=null;return result;
        } catch(IOException e){cancel();return null;}
    }
    synchronized void cancel() {
        if(stream!=null)try{stream.close();}catch(IOException ignored){}
        if(pending!=null)pending.delete();
        stream=null;pending=null;left=0;
    }
}
