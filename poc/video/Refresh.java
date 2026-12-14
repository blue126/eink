package local.notep.video;

import java.lang.reflect.Method;

// One per USB session. Serialize input, decoder output and UI deadlines.
final class Refresh implements Runnable {
    interface Ui {
        long now();
        void schedule(Runnable task,long delay);
        void cancel(Runnable task);
        boolean valid();
        int width();
        int height();
        void log(String message);
    }
    private final Ui ui;
    private final Object view;
    private Method request;
    private int partial;
    private int latest;
    private long due;

    Refresh(Ui ui,Object view,Class<?> api,String helper) {
        this.ui=ui;
        this.view=view;
        try {
            ui.log("default update mode="+api.getMethod("getDefaultUpdateMode").invoke(view));
        } catch(Exception | LinkageError e) {
            ui.log("default update mode unknown: "+e);
        }
        try {
            Class<?> modes=Class.forName(helper);
            if(!Boolean.TRUE.equals(modes.getMethod("supportRegal").invoke(null))) {
                ui.log("REGAL unavailable");
                return;
            }
            int regal=modes.getField("EINK_WAVEFORM_MODE_REAGL").getInt(null);
            partial=regal | modes.getField("EINK_UPDATE_MODE_PARTIAL").getInt(null);
            int full=modes.getField("EINK_UPDATE_MODE_FULL").getInt(null);
            if(full==0 || (partial & full)!=0) throw new IllegalArgumentException("ambiguous modes");
            request=api.getMethod("refreshScreen",int.class,int.class,int.class,int.class,int.class);
            ui.log("REGAL partial="+partial);
        } catch(Exception | LinkageError e) {
            ui.log("refresh unavailable: "+e);
        }
    }

    synchronized void input(int id,int flags) {
        if(request==null || (flags&14)==0) return;
        if((flags&6)==0 && latest==0) return;
        ui.cancel(this);
        due=0;
        latest=id;
    }

    synchronized void submitted(int id) {
        if(request==null || latest==0 || id<latest || due!=0) return;
        // A later IDR/follow-up may be the first output after a dropped frame.
        due=ui.now()+1000;
        ui.schedule(this,1000);
    }

    synchronized void close() {
        request=null;
        ui.cancel(this);
    }

    public void run() {
        Method action;
        synchronized(this) {
            if(request==null || due==0) return;
            long remaining=due-ui.now();
            if(remaining>0) {
                ui.cancel(this);
                ui.schedule(this,remaining);
                return;
            }
            action=request;
            latest=0;
            due=0;
        }
        // The UI thread owns the Surface. A slow vendor call must not block ACKs.
        if(!ui.valid()) return;
        try {
            // Keep the display perimeter out of the supplemental REGAL pass.
            int w=ui.width(), h=ui.height();
            int x=Math.max(1,w/32), y=Math.max(1,h/32);
            if(w<=2*x || h<=2*y) return;
            if(Boolean.FALSE.equals(action.invoke(view,x,y,w-2*x,h-2*y,partial)))
                throw new IllegalStateException("request rejected");
            ui.log("refresh requested mode="+partial);
        } catch(Exception | LinkageError e) {
            close();
            ui.log("refresh disabled: "+(e.getCause()==null ? e : e.getCause()));
        }
    }
}
