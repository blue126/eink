package local.notep.video;

import java.io.*;
import java.util.*;
import java.nio.ByteBuffer;
import java.util.concurrent.*;

public final class TouchTest {
    private static byte[] packet(int type,int... args) {
        ByteBuffer b=ByteBuffer.allocate(6+args.length*4);
        b.put((byte)90).put((byte)type).putInt(args.length*4);
        for(int v:args) b.putInt(v);
        return b.array();
    }

    private static void reconnect() throws Exception {
        ArrayBlockingQueue<byte[]> replies=new ArrayBlockingQueue<>(8);
        Output out=new Output(new OutputStream() {
            public void write(int b) { throw new AssertionError(); }
            public void write(byte[] bytes) { replies.add(bytes); }
        },e -> { throw new AssertionError(e); });
        out.start();
        try {
            // A single physical transfer can contain challenge-shaped bytes
            // in its video payload. Only a dedicated ten-byte write resets.
            byte[] partial=ByteBuffer.allocate(21).put((byte)90).put((byte)3)
                .putInt(2000).put((byte)1).putInt(1).put(packet(13,99)).array();
            byte[][] transfers={packet(13,40),packet(13,41),packet(1,1404,1872,1),
                partial,packet(13,42),packet(1,768,1024,0),packet(32)};
            Wire wire=new Wire(new InputStream() {
                int i;
                public int read() { throw new AssertionError(); }
                public int read(byte[] b,int off,int len) throws IOException {
                    if(i==1 || i==2 || i==5) {
                        byte[] reply;
                        try { reply=replies.poll(2,TimeUnit.SECONDS); }
                        catch(InterruptedException e) { throw new IOException(e); }
                        assert reply!=null && reply.length==50 && reply[1]==11;
                        assert ByteBuffer.wrap(reply).getInt(38)==(i==5 ? 42 : 39+i);
                    }
                    byte[] bytes=transfers[i++];
                    assert len>=16383;
                    System.arraycopy(bytes,0,b,off,bytes.length);
                    return bytes.length;
                }
            });
            wire.negotiate(out,200,0);
            assert wire.epoch==41 && wire.width==1404 && wire.touch;
            assert wire.header()==3;
            try {
                wire.data.readFully(new byte[wire.data.readInt()]);
                throw new AssertionError("truncated frame accepted");
            } catch(Wire.Restart restart) {
                assert restart.epoch==42;
                out.end(41);
                out.touch(41,Touch.DOWN,0,0,0);
                wire.negotiate(out,200,restart.epoch);
            }
            assert wire.epoch==42 && wire.width==768 && !wire.touch;
            assert wire.header()==32 && replies.isEmpty();
        } finally {
            out.stopWriting();
            out.join(1000);
        }
    }

    // A failed write ends the current session once; one from a replaced
    // session is ignored and the new HELLO still goes out.
    private static void writeFailures() throws Exception {
        int[] failed={0};
        Output dead=new Output(new OutputStream() {
            public void write(int b) { throw new AssertionError(); }
            public void write(byte[] b) throws IOException { throw new IOException("gone"); }
        },e -> ++failed[0]);
        try {
            dead.ready(41,200);
            dead.start();
            dead.join(2000);
            assert !dead.isAlive() && failed[0]==1;
        } finally {
            dead.stopWriting();
        }

        CountDownLatch writing=new CountDownLatch(1), release=new CountDownLatch(1);
        ArrayBlockingQueue<byte[]> written=new ArrayBlockingQueue<>(4);
        int[] stale={0};
        Output out=new Output(new OutputStream() {
            boolean first=true;
            public void write(int b) { throw new AssertionError(); }
            public void write(byte[] b) throws IOException {
                if(first) {
                    first=false;
                    writing.countDown();
                    try { release.await(); } catch(InterruptedException e) { throw new IOException(e); }
                    throw new IOException("old session");
                }
                written.add(b);
            }
        },e -> ++stale[0]);
        try {
            out.ready(41,200);
            out.start();
            assert writing.await(2,TimeUnit.SECONDS);
            out.ready(42,200);
            release.countDown();
            byte[] hello=written.poll(2,TimeUnit.SECONDS);
            assert hello!=null && hello[1]==11 && ByteBuffer.wrap(hello).getInt(38)==42;
            assert stale[0]==0;
        } finally {
            out.stopWriting();
            out.join(1000);
        }
    }

    // A reopened descriptor may still hold old FRAME or STOP transfers.
    // They are dropped without a reply until a fresh challenge arrives.
    private static void staleTransfers() throws Exception {
        byte[] frame=ByteBuffer.allocate(20).put((byte)90).put((byte)3).putInt(14).array();
        byte[][] transfers={frame,packet(32),packet(13,50),packet(1,768,1024,0)};
        ArrayBlockingQueue<byte[]> replies=new ArrayBlockingQueue<>(4);
        Output out=new Output(new OutputStream() {
            public void write(int b) { throw new AssertionError(); }
            public void write(byte[] b) { replies.add(b); }
        },e -> { throw new AssertionError(e); });
        out.start();
        Wire wire=new Wire(new InputStream() {
            int i;
            public int read() { throw new AssertionError(); }
            public int read(byte[] b,int off,int len) throws IOException {
                if(i==3) {
                    byte[] reply;
                    try { reply=replies.poll(2,TimeUnit.SECONDS); }
                    catch(InterruptedException e) { throw new IOException(e); }
                    assert reply!=null && ByteBuffer.wrap(reply).getInt(38)==50;
                }
                if(i>=transfers.length) throw new AssertionError("read past fixture");
                byte[] bytes=transfers[i++];
                System.arraycopy(bytes,0,b,off,bytes.length);
                return bytes.length;
            }
        });
        Throwable[] error={null};
        Thread t=new Thread(() -> {
            try { wire.negotiate(out,200,0); } catch(Throwable e) { error[0]=e; }
        });
        t.setDaemon(true);
        try {
            t.start();
            t.join(3000);
            assert !t.isAlive() : "negotiate did not finish";
            if(error[0]!=null) throw new AssertionError(error[0]);
            assert wire.epoch==50 && wire.width==768 && !wire.touch && replies.isEmpty();
        } finally {
            out.stopWriting();
            out.join(1000);
        }
    }

    public static void main(String[] args) throws Exception {
        reconnect();
        writeFailures();
        staleTransfers();
        List<Integer> actions=new ArrayList<>();
        Touch touch=new Touch((a,x,y,t) -> actions.add(a));
        // MotionEvent is relative to the fitted view, so margins are negative
        // or past the exclusive right/bottom edges.
        for(float u:new float[]{-1,702,Float.NaN,Float.POSITIVE_INFINITY})
            touch.event(Touch.DOWN,1,u,0,702,936,0);
        touch.event(Touch.DOWN,1,1,936,702,936,0);
        touch.event(Touch.DOWN,1,1,0,700,936,0);
        assert actions.isEmpty();
        touch.event(Touch.DOWN,1,100,30,702,936,1);
        touch.event(Touch.MOVE,2,200,30,702,936,2);
        touch.event(Touch.UP,1,100,30,702,936,3);
        touch.event(Touch.DOWN,1,100,30,702,936,4);
        touch.event(Touch.MOVE,1,100,30,1404,1872,5);
        touch.event(Touch.DOWN,1,100,30,702,936,6);
        touch.event(Touch.UP,1,702,30,702,936,7);
        assert actions.equals(Arrays.asList(1,4,1,4,1,4));

        List<Integer> burst=new ArrayList<>();
        Touch stationary=new Touch((a,x,y,t) -> burst.add(a));
        stationary.event(Touch.DOWN,1,300,222,1404,1872,0);
        for(int t=1;t<500;t++) stationary.event(Touch.MOVE,1,300,222,1404,1872,t);
        stationary.hold(500);
        assert burst.equals(Arrays.asList(Touch.DOWN,Touch.HOLD));
        for(int t=501;t<600;t++) stationary.event(Touch.MOVE,1,t,222,1404,1872,t);
        stationary.event(Touch.UP,1,601,222,1404,1872,600);
        assert Collections.frequency(burst,Touch.MOVE)==5;
        assert burst.get(burst.size()-1)==Touch.UP && !stationary.active();

        // Produce the wire fixture with the same writer the tablet uses.
        CountDownLatch complete=new CountDownLatch(6);
        ByteArrayOutputStream bytes=new ByteArrayOutputStream() {
            public synchronized void write(byte[] b,int off,int len) {
                super.write(b,off,len);
                complete.countDown();
            }
        };
        Output out=new Output(bytes,e -> { throw new AssertionError(e); });
        out.ready(41,200);
        out.touch(41,1,1,1,0);
        out.ready(42,200);
        out.ack(41,20);
        out.touch(41,3,1,1,20);
        out.start();
        out.ack(42,1);
        out.alive(42);
        Touch session=new Touch((a,x,y,t) -> out.touch(42,a,x,y,t));
        session.event(Touch.DOWN,1,701.8f,935.8f,702,936,6000);
        out.ack(42,2);
        session.event(Touch.UP,1,701.8f,935.8f,702,936,6100);
        assert complete.await(2,TimeUnit.SECONDS);
        out.stopWriting();
        out.join(1000);
        assert !out.isAlive();
        System.out.write(bytes.toByteArray());
        System.out.flush();

        // An unavailable USB writer cannot grow memory or block the UI.
        int[] failed={0};
        Output blocked=new Output(bytes,e -> ++failed[0]);
        blocked.ready(42,200);
        for(int i=0;i<10000;i++) blocked.touch(42,2,200,200,i);
        assert failed[0]==1;
    }
}
