package com.fretroom.practice;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.res.AssetFileDescriptor;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.media.*;
import android.net.Uri;
import android.os.*;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;

/** Local presentation; a single audio worker keeps playback and microphone mutually exclusive. */
public class MainActivity extends Activity {
    private WebView web;
    private final AtomicInteger generation=new AtomicInteger();
    private final ExecutorService audioWorker=Executors.newSingleThreadExecutor();
    private final ExecutorService fileWorker=Executors.newSingleThreadExecutor();
    private final AtomicBoolean analyzing=new AtomicBoolean();
    private volatile AudioRecord microphone;
    private volatile AudioTrack speaker;
    private AudioManager audioManager;
    private AudioFocusRequest focus;
    private MediaPlayer playback;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private RecordingStore recordings;
    private TakeImport takeImport;
    private ValueCallback<Uri[]> audioSelection;
    private Request pending;
    private File exportFile;
    private String noteImportStyle;
    private boolean active;
    private String playbackId="";
    private static class Request {
        String mode,pattern; int bpm; boolean demo,metronome,onePerBeat;
        Request(String mode,String pattern,int bpm){this.mode=mode;this.pattern=pattern;this.bpm=bpm;demo="example".equals(mode);}
    }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);audioManager=(AudioManager)getSystemService(AUDIO_SERVICE);
        recordings=new RecordingStore(this);recordings.recover();takeImport=new TakeImport(recordings);
        if(state!=null){noteImportStyle=state.getString("noteStyle");String exporting=state.getString("export");if(exporting!=null)try{exportFile=recordings.get(exporting);}catch(IOException ignored){}}
        getWindow().setStatusBarColor(Color.rgb(246,244,237));getWindow().setNavigationBarColor(Color.rgb(246,244,237));
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        FrameLayout root=new FrameLayout(this);root.setBackgroundColor(Color.rgb(246,244,237));
        root.setOnApplyWindowInsetsListener((view,insets)->{
            if(Build.VERSION.SDK_INT>=30){android.graphics.Insets bars=insets.getInsets(WindowInsets.Type.systemBars());view.setPadding(bars.left,bars.top,bars.right,bars.bottom);}
            else view.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            return insets;
        });
        if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);
        web=new WebView(this);web.setBackgroundColor(Color.rgb(246,244,237));web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings settings=web.getSettings();settings.setJavaScriptEnabled(true);settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);settings.setAllowContentAccess(false);settings.setAllowFileAccessFromFileURLs(false);settings.setAllowUniversalAccessFromFileURLs(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);settings.setMediaPlaybackRequiresUserGesture(true);
        WebView.setWebContentsDebuggingEnabled((getApplicationInfo().flags&android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE)!=0);
        web.addJavascriptInterface(new Bridge(),"FretroomNative");
        web.setWebChromeClient(new WebChromeClient(){
            @Override public boolean onShowFileChooser(WebView view,ValueCallback<Uri[]> callback,FileChooserParams params){
                if(audioSelection!=null)audioSelection.onReceiveValue(null);
                audioSelection=callback;
                Intent picker=new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("audio/*");
                try{startActivityForResult(picker,23);}
                catch(ActivityNotFoundException e){audioSelection=null;callback.onReceiveValue(null);notice("Audio picker unavailable.");}
                return true;
            }
        });
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest request){return true;}
            @Override public WebResourceResponse shouldInterceptRequest(WebView view,WebResourceRequest request){
                if(request.getUrl().toString().startsWith("file:///android_asset/"))return null;
                return new WebResourceResponse("text/plain","UTF-8",new ByteArrayInputStream(new byte[0]));
            }
            @Override public void onPageFinished(WebView view,String url){sendTakes("");}
        });
        root.addView(web,new FrameLayout.LayoutParams(-1,-1));setContentView(root);web.loadUrl("file:///android_asset/index.html");
    }
    private JSONObject message(String type,Object... pairs){JSONObject data=new JSONObject();try{data.put("type",type);for(int i=0;i<pairs.length;i+=2)data.put((String)pairs[i],pairs[i+1]);}catch(JSONException ignored){}return data;}
    private void emit(JSONObject data){runOnUiThread(()->{if(web!=null)web.evaluateJavascript("window.Fretroom && window.Fretroom.event("+data.toString()+")",null);});}
    private void send(JSONObject data,int token){runOnUiThread(()->{if(token==generation.get())emit(data);});}
    private void notice(String text){emit(message("notice","message",text));}
    private void releaseFocus(){if(focus!=null){audioManager.abandonAudioFocusRequest(focus);focus=null;}}
    private boolean acquireFocus(){
        releaseFocus();focus=new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            .setOnAudioFocusChangeListener(change->{if(change==AudioManager.AUDIOFOCUS_LOSS||change==AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)runOnUiThread(()->{stopSession();stopPlayback();});}).build();
        return audioManager.requestAudioFocus(focus)==AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
    }
    private void stopSession(){
        int token=generation.incrementAndGet();if(pending!=null&&"record".equals(pending.mode))emit(message("recordEnded"));pending=null;active=false;
        AudioRecord capture=microphone;AudioTrack player=speaker;
        try{if(capture!=null)capture.stop();}catch(IllegalStateException ignored){}
        try{if(player!=null){player.pause();player.flush();}}catch(IllegalStateException ignored){}
        releaseFocus();getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);send(message("stopped"),token);
    }
    private void begin(Request request){
        if(active||pending!=null)return;
        stopPlayback();
        if(!request.demo&&checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED){pending=request;requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO},11);return;}
        if(!acquireFocus()){emit(message("error","message","Audio is busy. Pause other audio and try again."));return;}
        active=true;int token=generation.incrementAndGet();getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        audioWorker.execute(()->runAudio(request,token));
    }
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] results){
        super.onRequestPermissionsResult(code,permissions,results);
        if(code==11&&pending!=null){Request request=pending;pending=null;
            if(results.length>0&&results[0]==PackageManager.PERMISSION_GRANTED)begin(request);
            else emit(message("error","message","Allow microphone access in Android Settings to practice, record or tune."));
        }
    }
    private AudioRecord createMicrophone(){
        boolean raw="true".equals(audioManager.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED));
        for(int rate:new int[]{48000,44100,16000})for(int source:new int[]{raw?MediaRecorder.AudioSource.UNPROCESSED:MediaRecorder.AudioSource.VOICE_RECOGNITION,MediaRecorder.AudioSource.MIC}){
            int min=AudioRecord.getMinBufferSize(rate,AudioFormat.CHANNEL_IN_MONO,AudioFormat.ENCODING_PCM_16BIT);if(min<=0)continue;
            try{AudioRecord record=new AudioRecord(source,rate,AudioFormat.CHANNEL_IN_MONO,AudioFormat.ENCODING_PCM_16BIT,Math.max(min*2,8192));if(record.getState()==AudioRecord.STATE_INITIALIZED)return record;record.release();}catch(IllegalArgumentException|SecurityException ignored){}
        }
        throw new IllegalStateException("Microphone could not be opened");
    }
    private AudioTrack outputTrack(int rate, int buffer, int transferMode) {
        return new AudioTrack.Builder()
                .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                .setAudioFormat(new AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setBufferSizeInBytes(buffer).setTransferMode(transferMode).build();
    }
    private void runAudio(Request request,int token){
        if(token!=generation.get()){if("record".equals(request.mode))emit(message("recordEnded"));return;}
        android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_AUDIO);
        AudioRecord capture=null;AudioTrack player=null;RandomAccessFile output=null;File part=null;int rate=48000;
        try{
            short[] sample=null;boolean recording="record".equals(request.mode),tuning="tuner".equals(request.mode);
            double countIn="practice".equals(request.mode)?2:0;
            if (request.metronome) countIn = TremoloMetronome.scoringStart(request.bpm);
            int sub=request.onePerBeat||"guided".equals(request.pattern)?1:"pimami".equals(request.pattern)?3:4;
            if(request.demo){
                rate=22050;sample=example(request,0,rate);
                int buffer = Math.max(4096, AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT));
                player = outputTrack(rate, buffer, AudioTrack.MODE_STREAM);
                speaker = player;
            } else {
                capture = createMicrophone();
                microphone = capture;
                rate = capture.getSampleRate();
                if (request.metronome) {
                    int outputRate = 24000;
                    short[] clicks = TremoloMetronome.track(outputRate, request.bpm, 30);
                    player = outputTrack(outputRate, clicks.length * 2, AudioTrack.MODE_STATIC);
                    if (player.write(clicks, 0, clicks.length) != clicks.length)
                        throw new IOException("Could not load metronome");
                    speaker = player;
                }
            }
            TremoloMetronome.ClickFilter clickFilter = request.metronome ? new TremoloMetronome.ClickFilter(rate) : null;
            if(token!=generation.get())return;
            if(recording){part=recordings.create();output=new RandomAccessFile(part,"rw");output.write(RecordingStore.header(rate,0));}
            // Examples are playback only: never create or feed a performance detector for them.
            PulseAnalyzer pulse="practice".equals(request.mode)?new PulseAnalyzer(rate,request.bpm,sub,countIn,request.metronome,frame->{
                send(message("frame","seconds",frame.seconds,"rms",frame.rms,"peak",frame.peak,"count",frame.count,"ready",frame.ready,
                    "onset",frame.onset,"gapMs",frame.gapMs,"tempo",frame.tempo,"spreadMs",frame.spreadMs,"sincePluck",frame.sincePluck,
                    "overallTempo",frame.overallTempo,"overallSpread",frame.overallSpread,"longGaps",frame.longGaps),token);
            }):null;
            PitchAnalyzer pitch=tuning||"guided".equals(request.pattern)?new PitchAnalyzer(rate,tuning?440:1100,(hz,clarity,rms)->send(message("pitch","hz",hz,"clarity",clarity,"rms",rms),token)):null;
            if(capture!=null)capture.startRecording();if(player!=null)player.play();
            send(message("started","countIn",countIn,"mode",request.mode,"sampleRate",rate,"metronome",request.metronome),token);
            short[] chunk=new short[Math.max(160,rate/100)];byte[] bytes=new byte[chunk.length*2];int processed=0;
            int limit=(int)Math.ceil((recording||tuning?300:request.demo?12:countIn+30)*rate),lastSent=0,lastSync=0;
            while(token==generation.get()&&processed<limit){
                int n;
                if(capture!=null){n=capture.read(chunk,0,Math.min(chunk.length,limit-processed),AudioRecord.READ_BLOCKING);if(n<=0){if(token!=generation.get())break;throw new IllegalStateException("Audio input stopped");}}
                else{n=Math.min(chunk.length,Math.min(limit-processed,sample.length-processed));if(n<=0)break;System.arraycopy(sample,processed,chunk,0,n);int written=player.write(chunk,0,n,AudioTrack.WRITE_BLOCKING);if(written<0){if(token!=generation.get())break;throw new IllegalStateException("Audio output stopped");}}
                processed+=n;
                if(clickFilter!=null)clickFilter.apply(chunk,n);
                if(pulse!=null)pulse.accept(chunk,n);if(pitch!=null)pitch.accept(chunk,n);
                if(output!=null){for(int i=0;i<n;i++){bytes[i*2]=(byte)chunk[i];bytes[i*2+1]=(byte)(chunk[i]>>8);}output.write(bytes,0,n*2);
                    if(processed-lastSync>=rate){long at=output.getFilePointer();output.seek(0);output.write(RecordingStore.header(rate,at-44));output.seek(at);lastSync=processed;}
                }
                if((recording||request.demo)&&processed-lastSent>=rate/10){
                    double energy=0,peak=0;for(int i=0;i<n;i++){double v=chunk[i]/32768.0;energy+=v*v;peak=Math.max(peak,Math.abs(v));}
                    send(message("level","seconds",processed/(double)rate,"rms",Math.sqrt(energy/n),"peak",peak),token);lastSent=processed;
                }
            }
        }catch(Exception e){if(token==generation.get())send(message("error","message","Audio interrupted. Check microphone access and close other audio apps."),token);}
        finally{
            if(capture!=null){try{capture.stop();}catch(IllegalStateException ignored){}capture.release();if(microphone==capture)microphone=null;}
            if(player!=null){try{player.stop();}catch(IllegalStateException ignored){}player.release();if(speaker==player)speaker=null;}
            if(output!=null){try{output.close();File saved=recordings.finish(part,rate);if(saved!=null)sendTakes(saved.getName());}catch(IOException e){notice("Recording could not be finalized. Free some space and reopen the app to recover it.");}}
            if("record".equals(request.mode))emit(message("recordEnded"));
            runOnUiThread(()->{if(token==generation.get())stopSession();});
        }
    }
    private short[] example(Request request,double countIn,int rate)throws IOException{
        byte[] bytes;try(InputStream in=getAssets().open("SteelStrings.wav");ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] chunk=new byte[8192];int n;while((n=in.read(chunk))>0)out.write(chunk,0,n);bytes=out.toByteArray();}
        ByteBuffer data=ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);int at=12,offset=0,length=0;
        while(at+8<=bytes.length){String tag=new String(bytes,at,4,StandardCharsets.US_ASCII);int size=data.getInt(at+4);if("data".equals(tag)){offset=at+8;length=size;break;}at+=8+size+(size&1);}
        if(length<rate*12*2)throw new IOException("Invalid guitar sample");
        int[] pattern;
        switch(request.pattern){case "pami":pattern=new int[]{0,5,4,3};break;case "pimami":pattern=new int[]{0,3,4,5,4,3};break;case "tremolo":pattern=new int[]{0,5,5,5};break;default:pattern=new int[]{0,3,4,5};}
        double[] mix=new double[(int)((countIn+30.5)*rate)];double gap=60.0/request.bpm/(request.onePerBeat?1:"pimami".equals(request.pattern)?3:4),time=countIn+.15;int i=0;
        while(time<countIn+30){int first=(int)(time*rate),sample=pattern[i%pattern.length]*rate*2;double gain=new double[]{.8,.55,.6,.62}[i%4];
            for(int j=0;j<rate*2&&first+j<mix.length;j++){double fade=j>rate*2-500?(rate*2-j)/500.0:1;mix[first+j]+=data.getShort(offset+(sample+j)*2)/32768.0*gain*fade;}
            time+=gap;i++;
        }
        double peak=0;for(double x:mix)peak=Math.max(peak,Math.abs(x));short[] pcm=new short[mix.length];for(i=0;i<pcm.length;i++)pcm[i]=(short)Math.round(mix[i]*.7/Math.max(.001,peak)*32767);return pcm;
    }

    private void sendTakes(String selected){emit(message("takes","takes",recordings.list(),"selected",selected));}
    private void stopPlayback(){
        handler.removeCallbacks(playbackTick);if(playback!=null){playback.release();playback=null;releaseFocus();}
        emit(message("playback","playing",false,"id",playbackId));
    }
    private final Runnable playbackTick=new Runnable(){@Override public void run(){
        if(playback!=null)try{emit(message("playback","playing",playback.isPlaying(),"position",playback.getCurrentPosition()/1000.0,"id",playbackId));if(playback.isPlaying())handler.postDelayed(this,150);}catch(IllegalStateException ignored){}
    }};
    private void playTake(String id,double position,double speed){
        if(active||pending!=null)return;
        // Pause is explicit in the bridge protocol. isPlaying() is invalid during preparation.
        if (position < 0) {
            if (id.equals(playbackId)) stopPlayback();
            return;
        }
        stopPlayback();
        try {
            boolean example = "romance-example".equals(id) || "note-example".equals(id);
            File file = example ? null : recordings.get(id);
            if (!acquireFocus()) throw new IOException();
            MediaPlayer p = new MediaPlayer();
            playback = p;
            playbackId = id;
            p.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build());
            if (example) {
                try (AssetFileDescriptor asset = getAssets().openFd("note-example".equals(id) ? "RomanceNoteStudy.wav" : "SpanishRomanceDemo.wav")) {
                    p.setDataSource(asset.getFileDescriptor(), asset.getStartOffset(), asset.getLength());
                }
            } else {
                p.setDataSource(file.getPath());
            }
            p.setOnPreparedListener(mp -> {
                if (playback != mp) return;
                try {
                    mp.seekTo((int) (position * 1000));
                    mp.setPlaybackParams(new PlaybackParams().setSpeed(speed == .75 ? .75f : 1f));
                    mp.start();
                    handler.post(playbackTick);
                } catch (IllegalStateException | IllegalArgumentException error) {
                    stopPlayback();
                    notice("Playback was interrupted. Tap play to try again.");
                }
            });
            p.setOnCompletionListener(mp->{if(playback==mp){stopPlayback();emit(message("playback","playing",false,"position",0,"id",playbackId));}});p.setOnErrorListener((mp,w,e)->{if(playback==mp){stopPlayback();notice("This recording could not be played.");}return true;});p.prepareAsync();
        }catch(Exception e){stopPlayback();notice("This recording could not be played.");}
    }
    private static final class ReviewException extends IOException {ReviewException(String message){super(message);}}
    private JSONObject measureOpening(byte[] wave) throws JSONException {
        ByteBuffer data = ByteBuffer.wrap(wave).order(ByteOrder.LITTLE_ENDIAN);
        int rate = data.getInt(24);
        data.position(44);
        int samples = data.remaining() / 2;
        // PulseAnalyzer timestamps attacks independently of the requested practice tempo.
        PulseAnalyzer detector = new PulseAnalyzer(rate, 60, 3, 0, frame -> {});
        short[] chunk = new short[2048];
        double energy = 0, frameEnergy = 0;
        int frameStart=0, sampleIndex=0, clipped=0;
        JSONArray levels = new JSONArray();
        while (data.remaining() >= 2) {
            int count = Math.min(chunk.length, data.remaining() / 2);
            for (int i = 0; i < count; i++) {
                chunk[i] = data.getShort();
                double amplitude = chunk[i] / 32768.0;
                energy += amplitude * amplitude;
                frameEnergy += amplitude * amplitude;
                if(Math.abs(amplitude)>=.995)clipped++;
                sampleIndex++;
                if(sampleIndex==Math.round((levels.length()+1)*rate/100.0) || sampleIndex==samples){
                    levels.put(Math.sqrt(frameEnergy/(sampleIndex-frameStart)));
                    frameEnergy=0;frameStart=sampleIndex;
                }
            }
            detector.accept(chunk, count);
        }
        return new JSONObject().put("hits", new JSONArray(detector.hitTimes()))
                .put("novelty",new JSONObject().put("first",detector.noveltyStart()).put("step",detector.noveltyStep()).put("values",new JSONArray(detector.novelty())))
                .put("tonalFraction",detector.tonalFraction()).put("levels",levels).put("clipFraction",clipped/(double)samples).put("rms", Math.sqrt(energy / samples)).put("duration", samples / (double)rate);
    }
    private String wifiStudioPage() throws IOException {
        URL entry=new URL("http://guitar.local:8767/studio");
        HttpURLConnection lookup=(HttpURLConnection)entry.openConnection();
        try {
            lookup.setInstanceFollowRedirects(false);
            lookup.setRequestMethod("HEAD");
            lookup.setConnectTimeout(5000);lookup.setReadTimeout(5000);
            int status=lookup.getResponseCode();
            String page=lookup.getHeaderField("Location");
            if(status!=302 || page==null || !page.matches("/[A-Za-z0-9_-]{24}/studio[.]html"))
                throw new IOException("Studio address unavailable");
            return new URL(entry,page).toString();
        } finally { lookup.disconnect(); }
    }
    private void analyzeTake(String id,String teachers,String lesson){
        boolean listening = teachers.startsWith("listen-");
        if(!analyzing.compareAndSet(false,true)){emit(message("analysisError","id",id,"request",teachers,"message","Another review is in progress. Try again shortly."));return;}
        emit(message("analysisStarted","id",id));
        new Thread(()->{
            HttpURLConnection connection=null;
            try{
                File file=recordings.get(id);if(recordings.info(file).getDouble("duration")<2)throw new ReviewException("Record at least 2 seconds; 15–30 seconds of the opening works best.");
                boolean full = teachers.endsWith("-full");
                byte[] opening = full ? null : recordings.opening(file);
                String address;
                try (InputStream in = getAssets().open("private-room.json")) {
                    address = new JSONObject(new String(readAll(in, 16384), StandardCharsets.UTF_8)).getString("url");
                } catch (FileNotFoundException noStudio) {
                    if (!getSharedPreferences("wifi-studio",MODE_PRIVATE).getBoolean("enabled",false))
                        throw new ReviewException("Connect your Wi-Fi studio for AI feedback.");
                    address=wifiStudioPage();
                }
                URL url=new URL(new URL(address),listening ? "api/listen" : "api/analyze");connection=(HttpURLConnection)url.openConnection();
                connection.setInstanceFollowRedirects(false);connection.setConnectTimeout(8000);connection.setReadTimeout(full ? 300000 : 180000);
                connection.setRequestMethod("POST");connection.setRequestProperty("Content-Type","audio/wav");connection.setRequestProperty("X-Fretroom-Teachers",teachers);
                if(listening && lesson!=null)connection.setRequestProperty("X-Fretroom-Lesson",lesson);
                connection.setDoOutput(true);connection.setFixedLengthStreamingMode(full ? file.length() : opening.length);
                try(OutputStream out=connection.getOutputStream()){
                    if (full) {
                        try(InputStream input=new FileInputStream(file)){
                            byte[] buffer=new byte[32768];int count;
                            while((count=input.read(buffer))!=-1)out.write(buffer,0,count);
                        }
                    } else out.write(opening);
                }
                int status=connection.getResponseCode();InputStream input=status==200?connection.getInputStream():connection.getErrorStream();
                JSONObject result;try(InputStream in=input){result=new JSONObject(new String(readAll(in,2000000),StandardCharsets.UTF_8));}
                if(status!=200)throw new ReviewException(result.optString("error","Review unavailable. Try again later."));
                if (listening) {
                    if (!result.has("status")) throw new ReviewException("Incomplete listening review. Try again.");
                    emit(message("analysis","id",id,"request",teachers,"result",result));
                    return;
                }
                JSONObject coaches = result.getJSONObject("coaches");
                JSONObject persistence = new JSONObject();
                for (String teacher : teachers.split(",")) {
                    if (!teacher.equals(coaches.getJSONObject(teacher).getString("teacher_id"))) {
                        throw new ReviewException("Incomplete teacher feedback. Try again.");
                    }
                }
                for (String teacher : teachers.split(",")) {
                    result.put("coach", coaches.getJSONObject(teacher));
                    persistence.put(teacher, recordings.saveReview(id, teacher, result));
                }
                result.remove("coach");
                emit(message("analysis","id",id,"result",result,"persisted",persistence));
            }catch(Exception e){emit(message("analysisError","id",id,"request",teachers,"message",e instanceof ReviewException?e.getMessage():"Review unavailable. Keep your phone on the computer’s Wi-Fi and try again. Your recording is saved."));}
            finally{if(connection!=null)connection.disconnect();analyzing.set(false);}
        },"Fretroom-review").start();
    }
    private static byte[] readAll(InputStream in,int limit)throws IOException{
        if(in==null)throw new IOException();ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] bytes=new byte[8192];int n;
        while((n=in.read(bytes))>0){if(out.size()+n>limit)throw new IOException("Too much data");out.write(bytes,0,n);}return out.toByteArray();
    }
    private void exportTake(String id,boolean share){
        try{File file=recordings.get(id);
            if(share){Uri uri=Uri.parse("content://"+getPackageName()+".takes/"+id);Intent intent=new Intent(Intent.ACTION_SEND).setType("audio/wav");
                intent.putExtra(Intent.EXTRA_STREAM,uri);intent.setClipData(ClipData.newRawUri("Recording",uri));intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);startActivity(Intent.createChooser(intent,"Share recording"));
            }else{if(exportFile!=null)return;exportFile=file;
                Intent intent=new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("audio/wav").addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_TITLE,id);
                startActivityForResult(intent,21);
            }
        }catch(Exception e){exportFile=null;notice("Recording could not be opened.");}
    }
    @Override protected void onActivityResult(int request,int result,Intent data){
        super.onActivityResult(request,result,data);
        if(request==23){
            if(audioSelection!=null){
                Uri uri=result==RESULT_OK&&data!=null?data.getData():null;
                audioSelection.onReceiveValue(uri!=null&&"content".equals(uri.getScheme())?new Uri[]{uri}:null);
                audioSelection=null;
            }
            return;
        }
        if(request==22){
            final String style=noteImportStyle;noteImportStyle=null;
            if(style==null || result!=RESULT_OK || data==null || data.getData()==null)return;
            Uri uri=data.getData();
            fileWorker.execute(()->{
                try(InputStream input=getContentResolver().openInputStream(uri)){
                    if(input==null)throw new IOException();
                    byte[] bytes=readAll(input,65536);
                    String notes=StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString();
                    if(notes.startsWith("\uFEFF"))notes=notes.substring(1);
                    if(notes.length()>16000 || notes.indexOf(0)>=0)throw new IOException();
                    emit(message("notesImported","style",style,"notes",notes));
                }catch(Exception e){emit(message("notesError","style",style,"message","Choose a UTF-8 text file up to 16,000 characters and 64 KB."));}
            });
            return;
        }
        if(request==21){File file=exportFile;exportFile=null;if(result!=RESULT_OK||data==null||data.getData()==null||file==null)return;
            Uri destination=data.getData();fileWorker.execute(()->{try(InputStream in=new FileInputStream(file);OutputStream out=getContentResolver().openOutputStream(destination,"w")){
                if(out==null)throw new IOException();byte[] chunk=new byte[8192];int n;while((n=in.read(chunk))>0)out.write(chunk,0,n);notice("Saved to Files.");
            }catch(IOException e){notice("Export failed. The original recording is still saved in Fretroom.");}});
        }
    }
    @Override protected void onSaveInstanceState(Bundle state){super.onSaveInstanceState(state);if(noteImportStyle!=null)state.putString("noteStyle",noteImportStyle);if(exportFile!=null)state.putString("export",exportFile.getName());}
    private final class Bridge {
        @JavascriptInterface public boolean beginImport(int rate,int samples){return takeImport.begin(rate,samples);}
        @JavascriptInterface public boolean importChunk(String data){return takeImport.append(data);}
        @JavascriptInterface public void cancelImport(){takeImport.cancel();}
        @JavascriptInterface public boolean finishImport(){
            File ready=takeImport.finish();if(ready==null)return false;
            sendTakes(ready.getName());return true;
        }
        @JavascriptInterface public void start(String pattern,int bpm,boolean demo,boolean metronome){
            if(pattern==null)return;
            boolean slow=pattern.endsWith("-slow");
            if(slow)pattern=pattern.substring(0,pattern.length()-5);
            if(!("guided".equals(pattern)||"pima".equals(pattern)||"pami".equals(pattern)||"pimami".equals(pattern)||"tremolo".equals(pattern))||bpm<30||bpm>120)return;
            Request request = new Request(demo ? "example" : "practice", pattern, bpm);
            request.onePerBeat=slow;
            request.metronome = metronome && !demo;
            runOnUiThread(() -> begin(request));
        }
        @JavascriptInterface public void record(){runOnUiThread(()->begin(new Request("record","pima",60)));}
        @JavascriptInterface public void tune(){runOnUiThread(()->begin(new Request("tuner","pima",60)));}
        @JavascriptInterface public void stop(){runOnUiThread(()->{stopSession();stopPlayback();});}
        @JavascriptInterface public void takes(){sendTakes("");}
        @JavascriptInterface public void play(String id,double position,double speed){runOnUiThread(()->playTake(id,position,speed));}
        @JavascriptInterface public void stopTakePlayback(){runOnUiThread(MainActivity.this::stopPlayback);}
        @JavascriptInterface public void seek(double seconds){runOnUiThread(()->{if(playback!=null)try{playback.seekTo((int)Math.max(0,seconds*1000));}catch(IllegalStateException ignored){}});}
        @JavascriptInterface public void save(String id){runOnUiThread(()->exportTake(id,false));}
        @JavascriptInterface public void shareTake(String id){runOnUiThread(()->exportTake(id,true));}
        @JavascriptInterface public boolean wifiStudioEnabled(){
            return getSharedPreferences("wifi-studio",MODE_PRIVATE).getBoolean("enabled",false);
        }
        @JavascriptInterface public void enableWifiStudio(){
            getSharedPreferences("wifi-studio",MODE_PRIVATE).edit().putBoolean("enabled",true).apply();
        }
        @JavascriptInterface public void measureTake(String id){
            fileWorker.execute(()->{
                try {
                    File take=recordings.get(id);
                    emit(message("studioMeasurement","id",id,"take",measureOpening(recordings.opening(take))));
                }catch(Exception error){emit(message("measureError","id",id,"message","Could not read the opening of this take. Try recording again."));}
            });
        }
        @JavascriptInterface public String readNotes(String style){
            return getSharedPreferences("lesson-context",MODE_PRIVATE).getString(style,"");
        }
        @JavascriptInterface public boolean writeNotes(String style,String notes){
            if(!("classical".equals(style)) || notes==null || notes.length()>16000)return false;
            return getSharedPreferences("lesson-context",MODE_PRIVATE).edit().putString(style,notes).commit();
        }
        @JavascriptInterface public void pickNotes(String style){
            if(!("classical".equals(style)))return;
            runOnUiThread(()->{
                Intent picker=new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
                picker.putExtra(Intent.EXTRA_MIME_TYPES,new String[]{"text/*","application/octet-stream"});
                noteImportStyle=style;
                try{startActivityForResult(picker,22);}catch(ActivityNotFoundException e){noteImportStyle=null;notice("File picker unavailable. Paste your lesson notes instead.");}
            });
        }
        @JavascriptInterface public String savedReview(String id, String teacher) {
            return recordings.readReview(id, teacher);
        }
        @JavascriptInterface public void analyzeLesson(String id, String teachers, String lesson) {
            if (teachers != null && teachers.matches("listen-classical(-romance)?(-full)?") && lesson != null
                    && lesson.length() <= 4096 && lesson.matches("[A-Za-z0-9+/=]+")) {
                analyzeTake(id, teachers, lesson);
            } else {
                emit(message("analysisError","id",id,"request",teachers,"message","Save the lesson settings again."));
            }
        }
        @JavascriptInterface public void analyze(String id, String teachers) {
            if (teachers != null && (teachers.matches("(jun|maya|theo|sora)(,(jun|maya|theo|sora)){0,3}") || teachers.matches("listen-classical(-romance)?(-full)?"))) {
                analyzeTake(id, teachers, null);
            }
        }
    }
    @Override protected void onPause(){super.onPause();if(active)stopSession();stopPlayback();}
    @Override protected void onDestroy(){if(audioSelection!=null)audioSelection.onReceiveValue(null);takeImport.cancel();stopSession();stopPlayback();audioWorker.shutdown();fileWorker.shutdown();if(web!=null){web.removeJavascriptInterface("FretroomNative");web.destroy();web=null;}super.onDestroy();}
}
