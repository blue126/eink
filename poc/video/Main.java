package local.notep.video;

import android.app.*;
import android.content.*;
import android.hardware.usb.*;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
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
    Pointer pointer;
    TextView status;
    Surface surface;
    volatile ParcelFileDescriptor current;
    final Handler handler=new Handler(Looper.getMainLooper());
    volatile Refresh refresh;
    Output output;
    Touch touch;
    boolean asked, resumed;
    static final String USB_STATE="android.hardware.usb.action.USB_STATE";
    int retryDelay=500;
    long retryAfter;
    final Runnable retryOpen=() -> probe(false);
    final Runnable keepAlive=new Runnable() {
        public void run() {
            if(touch==null || !touch.active()) return;
            touch.hold(SystemClock.uptimeMillis());
            handler.postDelayed(this,350);
        }
    };
    // The video surface remains untouched when only the mouse moves.
    final class Pointer extends View {
        final Paint paint=new Paint();
        final Path arrow=new Path();
        int x=-1,y=-1;
        Pointer() {
            super(Main.this);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            arrow.moveTo(0,0); arrow.lineTo(0,35); arrow.lineTo(9,26);
            arrow.lineTo(17,43); arrow.lineTo(24,40); arrow.lineTo(16,23);
            arrow.lineTo(30,23); arrow.close();
            paint.setStrokeJoin(Paint.Join.ROUND);
        }
        void move(int u,int v) {
            if(u==x && v==y) return;
            x=u; y=v;
            invalidate();
        }
        protected void onDraw(Canvas c) {
            if(x<0 || y<0) return;
            c.save();
            c.clipRect(view.getLeft(),view.getTop(),view.getRight(),view.getBottom());
            c.translate(view.getLeft(),view.getTop());
            c.scale(view.getWidth()/1404f,view.getHeight()/1872f);
            c.translate(x,y);
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(4);
            paint.setColor(0xffffffff);
            c.drawPath(arrow,paint);
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(0xff000000);
            c.drawPath(arrow,paint);
            c.restore();
        }
    }
    void cancelTouch() {
        handler.removeCallbacks(keepAlive);
        if(touch!=null) touch.cancel();
    }
    boolean onTouch(View v,MotionEvent e) {
        if(touch==null || !hasWindowFocus()) { cancelTouch(); return false; }
        int action;
        switch(e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN: action=Touch.DOWN; break;
            case MotionEvent.ACTION_UP: action=Touch.UP; break;
            case MotionEvent.ACTION_MOVE: action=Touch.MOVE; break;
            default: cancelTouch(); return true;
        }
        if(action==Touch.DOWN) cancelTouch();
        touch.event(action,e.getPointerCount(),e.getX(),e.getY(),v.getWidth(),v.getHeight(),e.getEventTime());
        if(action==Touch.DOWN && touch.active()) handler.postAtTime(keepAlive,e.getEventTime()+500);
        return true;
    }
    public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if(!focused) cancelTouch();
    }
    protected void onResume() { super.onResume(); resumed=true; probe(false); }
    protected void onPause() { resumed=false; cancelTouch(); super.onPause(); }

    final BroadcastReceiver receiver = new BroadcastReceiver() {
        public void onReceive(Context c, Intent i) {
            if (USB_STATE.equals(i.getAction())) {
                if(accessoryReady(i)) probe(false);
                else {
                    close();
                    retryDelay=500;
                    retryAfter=0;
                    showWaiting(i);
                }
            } else if (UsbManager.ACTION_USB_ACCESSORY_DETACHED.equals(i.getAction())) {
                asked = false;
                close();
                show(UsbState.UNPLUGGED);
            } else if(i.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED,false)) probe(false);
            else show("USB 授权被拒绝");
        }
    };

    public void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON |
                            WindowManager.LayoutParams.FLAG_FULLSCREEN);
        manager = (UsbManager)getSystemService(USB_SERVICE);
        FrameLayout root = new FrameLayout(this);
        view = new SurfaceView(this);
        view.setOnTouchListener(this::onTouch);
        root.addView(view, new FrameLayout.LayoutParams(3,4,Gravity.CENTER));
        pointer=new Pointer();
        root.addView(pointer,new FrameLayout.LayoutParams(-1,-1));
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
        filter.addAction(USB_STATE);
        registerReceiver(receiver,filter);
    }

    public void surfaceCreated(SurfaceHolder h) { surface=h.getSurface(); probe(false); }
    public void surfaceChanged(SurfaceHolder h,int f,int w,int height) { cancelTouch(); }
    public void surfaceDestroyed(SurfaceHolder h) { surface=null; close(); }
    protected void onNewIntent(Intent i) { super.onNewIntent(i); probe(false); }
    protected void onDestroy() { unregisterReceiver(receiver); close(); handler.removeCallbacksAndMessages(null); super.onDestroy(); }

    void show(String s) {
        Log.i(TAG,s);
        status.setText(s+"\n\n轻点重试 USB 授权");
        status.setVisibility(View.VISIBLE);
    }
    synchronized void close() {
        handler.removeCallbacks(retryOpen);
        pointer.move(-1,-1);
        cancelTouch();
        touch=null;
        ParcelFileDescriptor fd=current;
        current=null;
        if(refresh!=null) refresh.close();
        refresh=null;
        if(output!=null) output.stopWriting();
        output=null;
        if(fd!=null) try { fd.close(); } catch(IOException ignored) {}
    }
    void reopen(String reason) {
        show(reason+"，稍后自动重试");
        handler.removeCallbacks(retryOpen);
        handler.postAtTime(retryOpen,Math.max(retryAfter,SystemClock.uptimeMillis()+retryDelay));
        retryDelay=Math.min(8000,retryDelay*2);
    }
    void probe(boolean retry) {
        if (!resumed || surface==null || current!=null) return;
        if(SystemClock.uptimeMillis()<retryAfter) {
            handler.removeCallbacks(retryOpen);
            handler.postAtTime(retryOpen,retryAfter);
            return;
        }
        try { open(retry); }
        catch(IllegalArgumentException | IllegalStateException | SecurityException e) {
            reopen("USB 配件已变化，请检查连接和授权");
        }
    }
    void showWaiting(Intent state) {
        show(UsbState.waiting(state!=null,state!=null && state.getBooleanExtra("connected",false)));
    }
    static boolean accessoryReady(Intent state) {
        return UsbState.accessoryReady(state!=null,
            state!=null && state.getBooleanExtra("connected",false),
            state!=null && state.getBooleanExtra("configured",false),
            state!=null && state.getBooleanExtra("accessory",false));
    }
    void open(boolean retry) {
        Intent state=registerReceiver(null,new IntentFilter(USB_STATE));
        if(!accessoryReady(state)) {
            showWaiting(state);
            return;
        }
        UsbAccessory[] list=manager.getAccessoryList();
        if (list==null || list.length==0) { show(UsbState.WAITING); return; }
        if(list.length!=1) { show("请只连接一个 Mac 配件"); return; }
        UsbAccessory a=list[0];
        if (!"NoteP Lab".equals(a.getManufacturer()) ||
            !"NoteP Video".equals(a.getModel()) || !"1.0".equals(a.getVersion()) ||
            !"NoteP-Video".equals(a.getSerial())) {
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
        if (fd==null) { reopen("无法打开 USB 接口"); return; }
        current=fd;
        Surface target=surface;
        Output out=new Output(new FileOutputStream(fd.getFileDescriptor()),
            error -> finishSession(fd,"USB 写入中断 "+error));
        output=out;
        out.start();
        show("已授权，等待 Mac 连接");
        new Thread(() -> {
            try {
                stream(fd,target,out);
            } catch(Exception e) {
                if(current==fd) {
                    Log.e(TAG,"stream",e);
                    finishSession(fd,"视频中断 "+e);
                }
            } finally {
                out.stopWriting();
            }
        }).start();
    }
    void finishSession(ParcelFileDescriptor fd,String s) {
        handler.post(() -> {
            if(current!=fd) return;
            close();
            // USB_STATE can still say configured for ~1 s after EIO.
            // Allow a disconnect broadcast to invalidate that sticky state.
            retryAfter=SystemClock.uptimeMillis()+1500;
            reopen(s);
        });
    }
    static void require(boolean ok) throws IOException {
        if(!ok) throw new IOException("invalid video stream");
    }

    void stream(ParcelFileDescriptor fd,Surface target,Output out) throws Exception {
        Wire wire=new Wire(new FileInputStream(fd.getFileDescriptor()));
        int pending=0;
        while(current==fd) {
            wire.negotiate(out,getResources().getDisplayMetrics().densityDpi,pending);
            pending=0;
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
            synchronized(this) {
                if(current!=fd) { session.close(); return; }
                refresh=session;
            }
            try { decode(fd,target,out,wire,session); }
            catch(Wire.Restart restart) { pending=restart.epoch; }
        }
    }

    void decode(ParcelFileDescriptor fd,Surface target,Output out,Wire wire,Refresh session) throws Exception {
        DataInputStream in=wire.data;
        int epoch=wire.epoch, width=wire.width, height=wire.height;
        boolean enableTouch=wire.touch;
        MediaCodec codec=MediaCodec.createDecoderByType("video/avc");
        Log.i(TAG,"decoder="+codec.getName());
        Thread drain=new Thread(() -> {
            try {
                boolean visible=false;
                MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
                while(current==fd && refresh==session && !Thread.currentThread().isInterrupted()) {
                    int index=codec.dequeueOutputBuffer(info,20000);
                    if(index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED)
                        Log.i(TAG,"output="+codec.getOutputFormat());
                    if(index<0) continue;
                    int id=(int)(info.presentationTimeUs/100000);
                    if(refresh!=session) { codec.releaseOutputBuffer(index,false); break; }
                    codec.releaseOutputBuffer(index,true);
                    session.submitted(id);
                    out.ack(epoch,id);
                    if(!visible) {
                        visible=true;
                        runOnUiThread(() -> {
                            if(current!=fd || refresh!=session) return;
                            retryDelay=500;
                            status.setVisibility(View.GONE);
                            cancelTouch();
                            touch=enableTouch ? new Touch((a,x,y,t) -> {
                                if(refresh==session) out.touch(epoch,a,x,y,t);
                            }) : null;
                        });
                    }
                    if(id==1 || id%100==0) Log.i(TAG,"render submitted="+id);
                }
            } catch(Exception e) {
                session.close();
                handler.post(() -> {
                    if(current==fd && refresh==session) { close(); reopen("解码中断 "+e); }
                });
            }
        });
        try {
            byte[] data=new byte[1024*1024];
            int last=0;
            boolean started=false, needKey=true;
            while(current==fd) {
                int type=wire.header();
                if(type==32) return;
                int n=in.readInt();
                if(type==16) {
                    require(n==8 && width==1404);
                    int x=in.readInt(), y=in.readInt();
                    require((x==-1 && y==-1) || (x>=0 && x<width && y>=0 && y<height));
                    handler.post(() -> {
                        if(current==fd && refresh==session) pointer.move(x,y);
                    });
                    continue;
                }
                if(type==0 && n==0) { out.alive(epoch); continue; }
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
            }
            throw new EOFException();
        } finally {
            synchronized(this) {
                if(refresh==session) refresh=null;
            }
            out.end(epoch);
            session.close();
            runOnUiThread(() -> {
                if(current==fd && refresh==null) {
                    pointer.move(-1,-1);
                    cancelTouch();
                    touch=null;
                    show("等待 Mac 重新连接");
                }
            });
            drain.interrupt();
            drain.join();
            codec.release();
        }
    }
}
