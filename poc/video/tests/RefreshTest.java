package local.notep.video;

public class RefreshTest implements Refresh.Ui {
    public static final int EINK_UPDATE_MODE_FULL=32, EINK_UPDATE_MODE_PARTIAL=0,
            EINK_WAVEFORM_MODE_REAGL=6;
    static boolean supported=true;
    public static boolean supportRegal() { return supported; }
    long clock,deadline;
    boolean valid=true,denied;
    int calls,mode,errors;
    Runnable pending;
    public void log(String text) {
        if(text.contains("disabled") || text.contains("unavailable")) errors++;
    }
    public long now() { return clock; }
    public boolean valid() { return valid; }
    public void cancel(Runnable task) { if(pending==task) pending=null; }
    public void schedule(Runnable task,long delay) {
        assert pending==null;
        pending=task;
        deadline=clock+delay;
    }
    public int getDefaultUpdateMode() { return 7; }
    public int width() { return 1404; }
    public int height() { return 1872; }
    Refresh session;
    public void refreshScreen(int x,int y,int w,int h,int value) {
        if(Thread.holdsLock(session)) throw new AssertionError("firmware blocks ACKs");
        assert x>0 && y>0 && w>0 && h>0 && x+w<width() && y+h<height();
        calls++;
        if(denied) throw new SecurityException();
        mode=value;
    }
    Refresh open() { return session=new Refresh(this,this,getClass(),getClass().getName()); }
    void fire() {
        Runnable task=pending;
        pending=null;
        task.run();
    }
    void hostFlags(int off,int minor,int page,int follow) {
        assert off==1 && minor==8 && page==3 && follow==0;
        Refresh r=open();
        r.input(1,off); r.submitted(1);
        r.input(2,minor); r.submitted(2);
        assert pending==null;
        r.input(3,page); r.submitted(3);
        Runnable stale=pending;
        clock=900;
        r.input(4,minor);
        assert pending==null;
        clock=1000;
        stale.run();
        assert calls==0 && pending==null;
        r.input(5,follow);
        r.submitted(5); // frame 4 was dropped
        assert deadline==2000 && pending!=null;
        clock=1500;
        stale.run();
        assert calls==0 && deadline==2000;
        clock=2000;
        fire();
        assert calls==1 && mode==6;
    }
    void test() {
        Refresh r=open();
        r.input(1,1); r.submitted(1);
        assert pending==null;
        r.input(1,8); r.submitted(1);
        assert pending==null;
        r.input(2,4); r.submitted(2);
        clock=999;
        r.run();
        assert calls==0 && deadline==1000;
        r.input(3,2);
        assert pending==null;
        clock=2000;
        r.run();
        r.submitted(2);
        assert calls==0 && pending==null;
        r.submitted(3);
        clock=2500;
        r.input(4,1); r.submitted(4);
        assert deadline==3000;
        clock=3000;
        fire();
        r.run();
        assert calls==1 && mode==6; // Large changes also stay partial.
        r.input(5,2); r.submitted(5);
        clock=4000;
        fire();
        assert calls==2 && mode==6;
        r.input(6,4); r.submitted(6);
        Runnable stale=pending;
        r.close();
        assert pending==null;
        r=open();
        clock=6000;
        stale.run();
        r.input(1,4); r.submitted(1);
        valid=false;
        clock=7000;
        fire();
        assert calls==2;
        r.close();
        valid=true;
        r=new Refresh(this,this,getClass(),"missing.Helper");
        r.input(1,4); r.submitted(1);
        assert pending==null && errors==1;
        denied=true;
        r=open();
        r.input(1,4); r.submitted(1);
        clock=8000;
        fire();
        r.input(2,4); r.submitted(2);
        clock=9000;
        r.run();
        assert calls==3 && errors==2;
        supported=false;
        r=open();
        r.input(1,2); r.submitted(1);
        assert pending==null && errors==3;
    }
    public static void main(String[] args) {
        new RefreshTest().hostFlags(Integer.parseInt(args[0]),Integer.parseInt(args[1]),
                                    Integer.parseInt(args[2]),Integer.parseInt(args[3]));
        new RefreshTest().test();
        System.out.println("refresh OK");
    }
}
