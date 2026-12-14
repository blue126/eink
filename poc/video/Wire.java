package local.notep.video;

import java.io.*;
import java.nio.ByteBuffer;

// AOA delivers one short-terminated USB transfer per read. Keep that boundary
// even when DataInputStream.readFully is in the middle of a large FRAME.
final class Wire extends InputStream {
    static final class Restart extends IOException {
        final int epoch;
        Restart(int epoch) { this.epoch=epoch; }
    }
    private final InputStream usb;
    private final byte[] transfer=new byte[16384];
    private int index,limit;
    final DataInputStream data=new DataInputStream(this);
    int epoch,width,height;
    boolean touch;

    Wire(InputStream usb) { this.usb=usb; }
    private void fill() throws IOException {
        if(index<limit) return;
        index=limit=0;
        int n=usb.read(transfer);
        if(n<=0) throw new EOFException();
        if(n==10) {
            ByteBuffer packet=ByteBuffer.wrap(transfer);
            int id=packet.getInt(6);
            if(packet.getShort(0)!=0x5a0d || packet.getInt(2)!=4 || id==0)
                throw new IOException("invalid challenge");
            throw new Restart(id);
        }
        limit=n;
    }
    public int read() throws IOException {
        fill();
        return transfer[index++]&255;
    }
    public int read(byte[] b,int off,int len) throws IOException {
        if(len==0) return 0;
        fill();
        int n=Math.min(len,limit-index);
        System.arraycopy(transfer,index,b,off,n);
        index+=n;
        return n;
    }
    void negotiate(Output out,int dpi,int pending) throws IOException {
        for(;;) {
            try {
                if(pending==0) {
                    // Ignore leftover transfers when opening a new descriptor.
                    fill();
                    index=limit;
                    continue;
                }
                epoch=pending;
                out.ready(epoch,dpi);
                if(data.readUnsignedShort()!=0x5a01 || data.readInt()!=12)
                    throw new IOException("expected SIZE");
                width=data.readInt();
                height=data.readInt();
                int mode=data.readInt();
                if((width!=768 && width!=960 && width!=1404) || height!=width*4/3 ||
                   !(mode==0 || (width==1404 && mode==1)))
                    throw new IOException("invalid SIZE");
                touch=mode==1;
                return;
            } catch(Restart restart) { pending=restart.epoch; }
        }
    }
    int header() throws IOException {
        if(data.readUnsignedByte()!=90) throw new IOException("invalid video header");
        int type=data.readUnsignedByte();
        if(type==32 && data.readInt()!=0) throw new IOException("invalid STOP");
        return type;
    }
}
