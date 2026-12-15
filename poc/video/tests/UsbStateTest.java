package local.notep.video;

public final class UsbStateTest {
    private static void expect(boolean actual,boolean expected,String name) {
        if(actual!=expected) throw new AssertionError(name+": expected "+expected);
    }

    public static void main(String[] args) {
        expect(UsbState.accessoryReady(false,false,false,false),true,"no sticky state");
        expect(UsbState.accessoryReady(true,true,true,true),true,"configured accessory");
        expect(UsbState.accessoryReady(true,true,true,false),false,"configured MTP");
        expect(UsbState.accessoryReady(true,true,false,true),false,"unconfigured accessory");
        expect(UsbState.accessoryReady(true,false,true,true),false,"disconnected");
        expect(UsbState.accessoryReady(true,false,false,false),false,"empty state");
        expect(UsbState.waiting(true,false)==UsbState.UNPLUGGED,true,"cable out");
        expect(UsbState.waiting(true,true)==UsbState.WAITING,true,"MTP or switching");
        expect(UsbState.waiting(false,false)==UsbState.WAITING,true,"no sticky state");
        System.out.println("UsbStateTest ok");
    }
}
