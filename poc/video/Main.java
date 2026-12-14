package local.notep.video;

import android.app.*;
import android.content.*;
import android.hardware.usb.*;
import android.media.*;
import android.os.*;
import android.util.Log;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.nio.ByteBuffer;

public class Main extends Activity implements SurfaceHolder.Callback {
    static final String TAG = "NotePVideo", AUTH = "local.notep.video.USB";
    UsbManager manager;
    SurfaceView view;
    TextView status;
    Surface surface;
    volatile ParcelFileDescriptor current;
    Refresh refresh;
    boolean asked;

    final BroadcastReceiver receiver = new BroadcastReceiver() {
        public void onReceive(Context c, Intent i) {
            if (UsbManager.ACTION_USB_ACCESSORY_DETACHED.equals(i.getAction())) {
                asked = false;
                close();
                show("USB 已断开");
            } else probe(false);
        }
    };

    public void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON |
                            WindowManager.LayoutParams.FLAG_FULLSCREEN);
        manager = (UsbManager)getSystemService(USB_SERVICE);
        FrameLayout root = new FrameLayout(this);
        view = new SurfaceView(this);
        root.addView(view, new FrameLayout.LayoutParams(3,4,Gravity.CENTER));
        root.addOnLayoutChangeListener((v,l,t,r,bottom,ol,ot,or,ob) -> {
            int unit = Math.min((r-l)/3,(bottom-t)/4);
            ViewGroup.LayoutParams p = view.getLayoutParams();
            if (unit > 0 && (p.width != unit*3 || p.height != unit*4)) {
                p.width = unit*3; p.height = unit*4;
                view.setLayoutParams(p);
            }
        });
        status = new TextView(this);
        status.setTextSize(22);
        status.setGravity(Gravity.CENTER);
        status.setTextColor(0xff000000);
        status.setBackgroundColor(0xffffffff);
        status.setOnClickListener(v -> probe(true));
        root.addView(status);
        setContentView(root);
        view.getHolder().addCallback(this);
        IntentFilter filter = new IntentFilter(AUTH);
        filter.addAction(UsbManager.ACTION_USB_ACCESSORY_DETACHED);
        registerReceiver(receiver,filter);
    }

    public void surfaceCreated(SurfaceHolder h) { surface=h.getSurface(); probe(false); }
    public void surfaceChanged(SurfaceHolder h,int f,int w,int height) {}
    public void surfaceDestroyed(SurfaceHolder h) { surface=null; close(); }
    protected void onNewIntent(Intent i) { super.onNewIntent(i); probe(false); }
    protected void onDestroy() { unregisterReceiver(receiver); close(); super.onDestroy(); }

    void show(String s) {
        Log.i(TAG,s);
        status.setText(s+"\n\n轻点重新连接");
        status.setVisibility(View.VISIBLE);
    }
    void close() {
        ParcelFileDescriptor fd=current;
        current=null;
        if(refresh!=null) refresh.close();
        refresh=null;
        if (fd!=null) try { fd.close(); } catch(IOException ignored) {}
    }
    void probe(boolean retry) {
        if (surface==null || current!=null) return;
        UsbAccessory[] list=manager.getAccessoryList();
        if (list==null || list.length==0) { show("等待 Mac 启动 USB 视频"); return; }
        UsbAccessory a=list[0];
        // The M0 session can still be active after the round-trip test.
        if (!"NoteP Lab".equals(a.getManufacturer()) ||
            !("NoteP Video".equals(a.getModel()) || "AOA Check".equals(a.getModel()))) {
            show("配件不匹配"); return;
        }
        if (!manager.hasPermission(a)) {
            show("请允许访问 USB 配件");
            if (!asked || retry) {
                asked=true;
                manager.requestPermission(a,PendingIntent.getBroadcast(this,0,
                    new Intent(AUTH).setPackage(getPackageName()),0));
            }
            return;
        }
        ParcelFileDescriptor fd=manager.openAccessory(a);
        if (fd==null) { show("无法打开 USB 接口"); return; }
        current=fd;
        Surface target=surface;
        Handler handler=new Handler(Looper.getMainLooper());
        Refresh session=new Refresh(new Refresh.Ui() {
            public long now() { return SystemClock.uptimeMillis(); }
            public void schedule(Runnable task,long delay) { handler.postDelayed(task,delay); }
            public void cancel(Runnable task) { handler.removeCallbacks(task); }
            public int width() { return view.getWidth(); }
            public int height() { return view.getHeight(); }
            public boolean valid() {
                return current==fd && surface==target && target.isValid() && view.isAttachedToWindow();
            }
            public void log(String message) { Log.i(TAG,message); }
        },view,View.class,"android.onyx.ViewUpdateHelper");
        refresh=session;
        show("已连接，等待视频");
        new Thread(() -> {
            try {
                int frames=stream(fd,target,session);
                finishSession(fd,"已解码 "+frames+" 帧");
            } catch(Exception e) {
                session.close();
                Log.e(TAG,"stream",e);
                finishSession(fd,"视频中断 "+e);
            }
        }).start();
    }
    void finishSession(ParcelFileDescriptor fd,String s) {
        runOnUiThread(() -> { if(current==fd) { close(); show(s); } });
    }
    static void require(boolean ok) throws IOException {
        if (!ok) throw new IOException("invalid video stream");
    }

    int stream(ParcelFileDescriptor fd,Surface target,Refresh session) throws Exception {
        // Always read a full accessory transfer before parsing variable-length messages.
        DataInputStream in=new DataInputStream(new BufferedInputStream(
            new FileInputStream(fd.getFileDescriptor()) {
                // Android 6 accessory descriptors reject FIONREAD.
                public int available() { return 0; }
            },16384));
        FileOutputStream out=new FileOutputStream(fd.getFileDescriptor());
        out.write(ByteBuffer.allocate(50).put((byte)90).put((byte)11).putInt(44)
            .putInt(1404).putInt(1872).putInt(getResources().getDisplayMetrics().densityDpi)
            .putInt(0).putInt(1404).putInt(1872).putInt(20).array());
        require(in.readUnsignedShort()==0x5a01 && in.readInt()==12);
        int width=in.readInt(), height=in.readInt();
        require((width==768 || width==960 || width==1404) &&
                height==width*4/3 && in.readInt()==0);
        MediaCodec codec=MediaCodec.createDecoderByType("video/avc");
        Log.i(TAG,"decoder="+codec.getName());
        Thread drain=new Thread(() -> {
            try {
                MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
                ByteBuffer ack=ByteBuffer.allocate(10);
                ack.put((byte)90).put((byte)12).putInt(4);
                while(current==fd && !Thread.currentThread().isInterrupted()) {
                    int index=codec.dequeueOutputBuffer(info,20000);
                    if(index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED)
                        Log.i(TAG,"output="+codec.getOutputFormat());
                    if(index<0) continue;
                    int id=(int)(info.presentationTimeUs/100000);
                    codec.releaseOutputBuffer(index,true);
                    session.submitted(id);
                    ack.putInt(6,id);
                    out.write(ack.array());
                    if(id==1 || id%100==0) Log.i(TAG,"render submitted="+id);
                }
            } catch(Exception e) {
                session.close();
                Log.e(TAG,"decoder",e); finishSession(fd,"解码中断 "+e);
            }
        });
        try {
            byte[] data=new byte[1024*1024];
            int last=0, count=0;
            boolean started=false, needKey=true;
            while(current==fd) {
                require(in.readUnsignedByte()==90);
                int type=in.readUnsignedByte(), n=in.readInt();
                if(type==32 && n==0) return count;
                if(type==0 && n==0) continue;
                if(type==2) {
                    require(n>0 && n<=4096);
                    in.readFully(data,0,n);
                    if(!started) {
                        MediaFormat format=MediaFormat.createVideoFormat("video/avc",width,height);
                        format.setByteBuffer("csd-0",ByteBuffer.wrap(data,0,n).slice());
                        codec.configure(format,target,null,0);
                        codec.start();
                        started=true;
                        drain.start();
                    }
                    continue;
                }
                require(started && type==3 && n>5 && n<=data.length+5);
                int flags=in.readUnsignedByte();
                boolean key=(flags&1)!=0;
                int id=in.readInt();
                session.input(id,flags);
                n-=5;
                in.readFully(data,0,n);
                if(id!=last+1) needKey=true;
                last=id;
                if(needKey && !key) continue;
                needKey=false;
                int index=codec.dequeueInputBuffer(500000);
                if(index<0) throw new IOException("decoder input timeout");
                ByteBuffer input=codec.getInputBuffer(index);
                input.clear();
                require(n<=input.remaining());
                input.put(data,0,n);
                codec.queueInputBuffer(index,0,n,id*100000L,key?MediaCodec.BUFFER_FLAG_KEY_FRAME:0);
                count++;
                if(count==1) runOnUiThread(() -> { if(current==fd) status.setVisibility(View.GONE); });
            }
            throw new EOFException();
        } finally {
            session.close();
            drain.interrupt();
            drain.join();
            codec.release();
        }
    }
}
