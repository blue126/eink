package local.notep.video;

// Pure rule for the hidden android.hardware.usb.action.USB_STATE broadcast.
final class UsbState {
    private UsbState() {}

    // Android 6 may still list the previous accessory after switching to
    // MTP. Reopening that descriptor can block the next AOA request, so only
    // a connected, configured accessory function counts as ready. Without a
    // sticky state at all, fall back to the accessory list alone.
    static boolean accessoryReady(boolean present,boolean connected,boolean configured,boolean accessory) {
        return !present || (connected && configured && accessory);
    }
}
