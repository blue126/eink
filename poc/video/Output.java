package local.notep.video;

import java.io.*;
import java.nio.ByteBuffer;
import java.util.concurrent.ArrayBlockingQueue;

// One USB writer, including HELLO and ACK. Neither UI nor codec waits on USB.
final class Output extends Thread {
    interface Failure { void failed(IOException error); }
    private final ArrayBlockingQueue<byte[]> queue=new ArrayBlockingQueue<>(32);
    private final OutputStream stream;
    private final Failure failure;
    private boolean closed;
    private int epoch, sequence;

    Output(OutputStream stream,Failure failure) {
        this.stream=stream;
        this.failure=failure;
    }
    private ByteBuffer packet(int type,int bytes) {
        return ByteBuffer.allocate(bytes+6).put((byte)90).put((byte)type).putInt(bytes);
    }
    private void offer(ByteBuffer buffer) {
        if(!closed && !queue.offer(buffer.array())) {
            stopWriting();
            failure.failed(new IOException("USB 输出积压"));
        }
    }
    synchronized void ready(int id,int dpi) {
        queue.clear();
        epoch=id;
        sequence=0;
        offer(packet(11,44).putInt(1404).putInt(1872).putInt(dpi)
            .putInt(0).putInt(1404).putInt(1872).putInt(20)
            .putInt(0x4e505432).putInt(id).putInt(1)); // HELLO bit 0: separate pointer layer
    }
    synchronized void end(int id) {
        if(epoch==id) { epoch=0; queue.clear(); }
    }
    synchronized void ack(int id,int frame) {
        if(epoch==id) offer(packet(12,8).putInt(id).putInt(frame));
    }
    synchronized void alive(int id) {
        if(epoch==id) offer(packet(15,4).putInt(id));
    }
    synchronized void touch(int id,int action,int x,int y,int elapsed) {
        if(epoch==id) offer(packet(14,24).putInt(id).putInt(++sequence)
            .putInt(action).putInt(x).putInt(y).putInt(elapsed));
    }
    synchronized void stopWriting() {
        closed=true;
        queue.clear();
        interrupt();
    }
    public void run() {
        try {
            while(!isInterrupted()) {
                byte[] packet=queue.take();
                try { stream.write(packet); }
                catch(IOException e) {
                    int id=ByteBuffer.wrap(packet).getInt(packet[1]==11 ? 38 : 6);
                    synchronized(this) {
                        if(closed || epoch!=id) continue;
                        stopWriting();
                        failure.failed(e);
                    }
                }
            }
        } catch(InterruptedException stopped) {
            interrupt();
        }
    }
}
