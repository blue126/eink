package local.notep.video;

// UI thread only. Coordinates are local to the fitted video view, never the root.
final class Touch {
    static final int DOWN=1, MOVE=2, UP=3, CANCEL=4, HOLD=5;
    interface Sink { void send(int action, int x, int y, int elapsed); }
    private final Sink sink;
    private int width, height, x, y;
    private long start;
    private boolean active;
    Touch(Sink sink) { this.sink=sink; }

    boolean active() { return active; }
    void cancel() {
        if (active) sink.send(CANCEL,x,y,0);
        active=false;
    }
    void event(int action,int fingers,float u,float v,int w,int h,long time) {
        if (action==DOWN) cancel();
        if (fingers!=1 || !(u>=0 && u<w && v>=0 && v<h) ||
            w<3 || h<4 || w*4!=h*3 || action==CANCEL) {
            cancel();
            return;
        }
        if (action==DOWN) {
            active=true;
            start=time;
            width=w;
            height=h;
        }
        if (!active) return;
        if (width!=w || height!=h || time<start || time-start>60000) {
            cancel();
            return;
        }
        x=(int)(u*1404.0/w);
        y=(int)(v*1872.0/h);
        sink.send(action,x,y,(int)(time-start));
        if (action==UP) active=false;
    }
    void hold(long now) {
        if (!active) return;
        if (now-start>60000) cancel();
        else sink.send(HOLD,x,y,(int)(now-start));
    }
}
