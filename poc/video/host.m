#import <Foundation/Foundation.h>
#import <VideoToolbox/VideoToolbox.h>
#import <CoreText/CoreText.h>
#include <libusb.h>
#include <unistd.h>
#import "desktop.h"
#include <arpa/inet.h>
#include <CommonCrypto/CommonDigest.h>
#include <signal.h>
#include <fcntl.h>
#include "daily.h"

static libusb_device_handle *usb;
static int inEP, outEP;
static int width=768, height=1024;
static const int fps=10;
static void check(int rc, const char *what) {
    if (rc) { fprintf(stderr,"%s failed (%d)\n",what,rc); exit(1); }
}
static double now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC)/1e9; }

static bool daily,interactive,streaming,desktop,localPointer;
static uint32_t epoch,sequence;
static double lastPeer;
static volatile sig_atomic_t stopping;
static void interrupted(int sig) { stopping=1; }
static void checkStop(void) {
    if(!stopping && (!daily || getppid()!=1)) return;
    cancelControl();
    if(streaming) {
        uint8_t stop[]={90,32,0,0,0,0};
        int n;
        libusb_bulk_transfer(usb,outEP,stop,sizeof stop,&n,250);
    }
    exit(0);
}
static void deny(int code,const char *message) {
    fprintf(stderr,"%s\n",message);
    exit(code);
}

static void lockDesktop(void) {
    char lock[PATH_MAX];
    size_t len=confstr(_CS_DARWIN_USER_TEMP_DIR,lock,sizeof lock);
    if(!len || len>=sizeof lock || strlcat(lock,"local.notep.desktop.lock",sizeof lock)>=sizeof lock ||
       open(lock,O_CREAT|O_RDWR|O_NOFOLLOW|O_EXLOCK|O_NONBLOCK,0600)<0)
        deny(BUSY,"Close other NoteP desktop sessions");
}
static void checkAccess(void) {
    checkStop();
    if(desktop && (!CGPreflightScreenCaptureAccess() || (interactive && !canControl())))
        deny(ACCESS,"Screen recording or Accessibility permission revoked");
}

static bool connectDevice(Device *identity,bool *accessory) {
    libusb_device **list;
    ssize_t n=libusb_get_device_list(NULL,&list);
    if(n<0) check((int)n,"list devices");
    libusb_device *match=NULL;
    struct libusb_device_descriptor desc;
    for(int i=0;i<n;i++) {
        struct libusb_device_descriptor d;
        bool mode;
        if(libusb_get_device_descriptor(list[i],&d)) continue;
        int selection=selectCandidate(match!=NULL,d.idVendor,d.idProduct,&mode);
        if(!selection) continue;
        if(selection==AMBIGUOUS_DEVICE) deny(AMBIGUOUS_DEVICE,"Multiple USB candidates. Connect only one NoteP.");
        match=list[i];
        desc=d;
        *accessory=mode;
    }
    if(match) {
        check(libusb_open(match,&usb),"open");
        unsigned char product[128]={0}, serial[256]={0}, digest[CC_SHA256_DIGEST_LENGTH];
        identity->bus=libusb_get_bus_number(match);
        identity->count=libusb_get_port_numbers(match,identity->ports,sizeof identity->ports);
        if(identity->count<=0 ||
           libusb_get_string_descriptor_ascii(usb,desc.iProduct,product,sizeof product)<=0 ||
           strcmp((char*)product,"NoteP") ||
           libusb_get_string_descriptor_ascii(usb,desc.iSerialNumber,serial,sizeof serial)<=0)
            deny(IDENTITY,"Cannot verify NoteP product, port or serial");
        CC_SHA256(serial,(CC_LONG)strlen((char*)serial),digest);
        for(int i=0;i<sizeof digest;i++) snprintf(identity->serial+i*2,3,"%02x",digest[i]);
    }
    libusb_free_device_list(list,1);
    return usb!=NULL;
}
// libusb dispatches arrivals while we handle events. Always rescan the full
// device list afterwards so ambiguity and port/serial checks still apply.
static int arrived(libusb_context *ctx, libusb_device *dev,
                   libusb_hotplug_event event, void *data) {
    *(int *)data=1;
    return 0;
}
static void waitForUSB(bool watching,int *changed) {
    if(!watching) { usleep(200000); return; }
    struct timeval timeout={0,800000};
    int rc=libusb_handle_events_timeout_completed(NULL,&timeout,changed);
    *changed=0;
    if(rc!=LIBUSB_ERROR_INTERRUPTED) check(rc,"USB events");
}
static void setup(bool start) {
    check(libusb_init(NULL),"USB init");
    Device device={0};
    bool accessory=false;
    if(daily) puts("WAIT");
    libusb_hotplug_callback_handle watcher;
    int changed=0;
    bool watching=libusb_has_capability(LIBUSB_CAP_HAS_HOTPLUG) &&
        !libusb_hotplug_register_callback(NULL,LIBUSB_HOTPLUG_EVENT_DEVICE_ARRIVED,0,
            LIBUSB_HOTPLUG_MATCH_ANY,LIBUSB_HOTPLUG_MATCH_ANY,LIBUSB_HOTPLUG_MATCH_ANY,
            arrived,&changed,&watcher);
    double until=now()+20;
    while(!connectDevice(&device,&accessory)) {
        if(!daily && (start || now()>=until)) deny(RETRY,"Connect a NoteP first");
        checkAccess();
        waitForUSB(watching,&changed);
    }
    checkAccess();
    if(daily) {
        if(!approved(getenv("NOTEP_DEVICE"),device.serial)) {
            printf("PAIR %s\n",device.serial);
            exit(TRUST);
        }
    } else {
        check(start==accessory,"USB mode: start for MTP or listen for accessory");
        if(interactive) {
            id trust=[(id)CFPreferencesCopyAppValue(CFSTR("TrustedNoteP"),CFSTR("local.notep.desktop")) autorelease];
            if(![trust isKindOfClass:NSString.class] || !approved([trust UTF8String],device.serial)) {
                interactive=false;
                puts("View only: first trust this device in the NoteP menu");
            }
        }
    }
    if(!accessory) {
        checkAccess();
        unsigned char version[2];
        check(libusb_control_transfer(usb,0xc0,51,0,0,version,2,2000)!=2 ||
              version[0]!=2 || version[1],"AOA version");
        const char *info[]={"NoteP Lab","NoteP Video","M1","1.0","","NoteP-Video"};
        for(int i=0;i<6;i++) if(*info[i]) {
            checkAccess();
            int n=(int)strlen(info[i])+1;
            check(libusb_control_transfer(usb,0x40,52,0,i,(void*)info[i],n,2000)!=n,"AOA identity");
        }
        checkAccess();
        check(libusb_control_transfer(usb,0x40,53,0,0,NULL,0,2000),"AOA start");
        libusb_close(usb); usb=NULL;
        if(daily) puts("SWITCH");
        double switchStarted=now();
        until=switchStarted+20;
        while(now()<until) {
            checkAccess();
            waitForUSB(watching,&changed);
            Device next={0};
            if(!connectDevice(&next,&accessory)) continue;
            if(!sameUSB(&device,&next)) deny(IDENTITY,"USB identity changed during AOA switch");
            if(accessory) break;
            libusb_close(usb); usb=NULL;
            // A failed START leaves MTP visible. A slow FunctionFS startup
            // instead leaves the port empty, so retain its full deadline.
            if(daily && now()-switchStarted>=2) deny(RETRY,"NoteP still in MTP");
        }
        check(!usb,"find accessory");
    }
    if(watching) libusb_hotplug_deregister_callback(NULL,watcher);
    struct libusb_config_descriptor *cfg;
    check(libusb_get_active_config_descriptor(libusb_get_device(usb),&cfg),"configuration");
    check(!cfg->bNumInterfaces || !cfg->interface[0].num_altsetting,"missing interface");
    const struct libusb_interface_descriptor *d=cfg->interface[0].altsetting;
    check(d->bInterfaceNumber || d->bInterfaceClass!=255 || d->bInterfaceSubClass==0x42,"AOA interface");
    for(int i=0;i<d->bNumEndpoints;i++) {
        const struct libusb_endpoint_descriptor *ep=&d->endpoint[i];
        if((ep->bmAttributes&3)!=2) continue;
        if(ep->bEndpointAddress&128) inEP=ep->bEndpointAddress;
        else outEP=ep->bEndpointAddress;
    }
    libusb_free_config_descriptor(cfg);
    check(!inEP || !outEP,"bulk endpoints");
    check(libusb_claim_interface(usb,0),"claim");
    puts("Waiting for NoteP Video permission");
    // Opening the tablet app late can lose the first challenge. Retry in
    // this session, accepting only the most recent challenge response.
    double deadline=now()+(daily ? 30 : 180), resend=0;
    while(now()<deadline) {
        checkAccess();
        if(now()>=resend) {
            uint32_t previous=epoch;
            do { epoch=arc4random(); } while(!epoch || epoch==previous);
            uint32_t nonce=htonl(epoch);
            uint8_t request[]={90,13,0,0,0,4,0,0,0,0};
            memcpy(request+6,&nonce,4);
            int written=0;
            int rc=libusb_bulk_transfer(usb,outEP,request,sizeof request,&written,1000);
            if(rc==LIBUSB_ERROR_TIMEOUT && !written) continue;
            check(rc || written!=sizeof request,"challenge");
            resend=now()+2;
        }
        uint8_t hello[64]; int n;
        int rc=libusb_bulk_transfer(usb,inEP,hello,sizeof hello,&n,500);
        if(rc==LIBUSB_ERROR_TIMEOUT) continue;
        check(rc,"hello");
        Input unused;
        if(parseReverse(hello,n,epoch,false,&unused)==READY) {
            localPointer=desktop && (word(hello+42)&1);
            if(daily) printf("VERIFIED %s\n",device.serial);
            return;
        }
    }
    deny(TABLET,"Open updated NoteP Video and grant USB permission");
}
static bool receiveMessage(int timeout);
static void message(uint8_t type, const void *data, uint32_t len) {
    uint8_t header[]={90,type,len>>24,len>>16,len>>8,len};
    NSMutableData *packet=[NSMutableData dataWithBytes:header length:6];
    if(len) [packet appendBytes:data length:len];
    // A short packet terminates each accessory read, including the final fragment.
    double nextCheck=now()+.03;
    for(size_t pos=0;pos<packet.length;) {
        checkStop();
        if(interactive && now()>=nextCheck) {
            checkControl(now());
            receiveMessage(1);
            nextCheck=now()+.03;
        }
        int chunk=fragmentLength(packet.length-pos), sent;
        check(libusb_bulk_transfer(usb,outEP,(uint8_t*)packet.bytes+pos,chunk,&sent,350),"send");
        check(sent!=chunk,"short write");
        pos+=sent;
    }
}
static void label(CGContextRef c, NSString *text, CGFloat y, CGFloat size) {
    CTFontRef font=CTFontCreateWithName(CFSTR("Menlo"),size,NULL);
    NSDictionary *attrs=@{(id)kCTFontAttributeName:(id)font};
    NSAttributedString *s=[[NSAttributedString alloc] initWithString:text attributes:attrs];
    CTLineRef line=CTLineCreateWithAttributedString((CFAttributedStringRef)s);
    CGContextSetTextPosition(c,(768-CTLineGetTypographicBounds(line,NULL,NULL,NULL))/2,y);
    CTLineDraw(line,c);
    CFRelease(line); [s release]; CFRelease(font);
}
static void draw(CVPixelBufferRef pixel,int frame) {
    CVPixelBufferLockBaseAddress(pixel,0);
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef c=CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pixel),width,height,8,
        CVPixelBufferGetBytesPerRow(pixel),rgb,kCGBitmapByteOrder32Little|kCGImageAlphaNoneSkipFirst);
    check(!c,"bitmap");
    CGContextSetGrayFillColor(c,1,1);
    CGContextFillRect(c,CGRectMake(0,0,width,height));
    CGContextScaleCTM(c,width/768.0,height/1024.0);
    CGContextSetGrayFillColor(c,0,1);
    for(int i=0;i<4;i++) {
        int x=i&1 ? 748:20, y=i&2 ? 1004:20;
        CGContextFillRect(c,CGRectMake(x,y,i&1?-60:60,i&2?-6:6));
        CGContextFillRect(c,CGRectMake(x,y,i&1?-6:6,i&2?-60:60));
    }
    label(c,@"NOTE P   /   USB VIDEO",870,38);
    label(c,[NSString stringWithFormat:@"FRAME %06d",frame],744,70);
    CGContextSetLineWidth(c,6);
    CGContextStrokeEllipseInRect(c,CGRectMake(224,328,320,320));
    double a=frame*2*M_PI/100;
    CGContextFillEllipseInRect(c,CGRectMake(365+120*sin(a),469+120*cos(a),38,38));
    label(c,[NSString stringWithFormat:@"Reading test   %d x %d   10 fps",width,height],220,28);
    label(c,@"The quick brown fox jumps over the lazy dog.",160,20);
    label(c,@"0123456789   Il1   O0   H.264 / AVC",112,15);
    CGContextRelease(c); CGColorSpaceRelease(rgb);
    CVPixelBufferUnlockBaseAddress(pixel,0);
}

static void encode(void *ctx,void *ref,OSStatus status,VTEncodeInfoFlags flags,CMSampleBufferRef sample) {
    check(status,"encode callback"); check(!sample,"dropped by encoder");
    CFRetain(sample);
    *(CMSampleBufferRef*)ref=sample;
}
// Retry before assigning a wire ID. A rejected picture may have become an
// encoder reference, so the replacement must start a fresh prediction chain.
static CMSampleBufferRef picture(VTCompressionSessionRef session,CVPixelBufferRef pixel,
        int64_t tick,int hz,bool force,bool qualityMode,int *retries) {
    static const double levels[]={.90,.60,.35,.18,.0};
    for(int i=0;i<(int)(sizeof levels/sizeof levels[0]);i++) {
        if(i) {
            (*retries)++;
            check(VTSessionSetProperty(session,kVTCompressionPropertyKey_Quality,
                  (CFNumberRef)@(levels[i])),"reduce frame size");
        }
        CMSampleBufferRef sample=NULL;
        CFDictionaryRef options=(force || i) ?
            (CFDictionaryRef)@{(id)kVTEncodeFrameOptionKey_ForceKeyFrame:@YES} : NULL;
        check(VTCompressionSessionEncodeFrame(session,pixel,CMTimeMake(tick,hz),
              CMTimeMake(1,hz),options,&sample,NULL),"encode frame");
        check(VTCompressionSessionCompleteFrames(session,kCMTimeInvalid),"flush");
        check(!sample,"missing sample");
        if(!qualityMode || CMSampleBufferGetTotalSampleSize(sample)<=MAX_ACCESS_UNIT) {
            if(i) {
                CFArrayRef attrs=CMSampleBufferGetSampleAttachmentsArray(sample,true);
                check(CFDictionaryContainsKey(CFArrayGetValueAtIndex(attrs,0),
                      kCMSampleAttachmentKey_NotSync),"replacement frame not independently decodable");
                check(VTSessionSetProperty(session,kVTCompressionPropertyKey_Quality,
                      (CFNumberRef)@(levels[0])),"restore quality");
            }
            return sample;
        }
        CFRelease(sample);
    }
    deny(RETRY,"Picture exceeds the tablet frame limit at minimum quality");
    return NULL;
}
static void sendFrame(CMSampleBufferRef sample,int idNum,bool refresh,enum Change change,FILE *file) {
    static const uint8_t prefix[]={0,0,0,1};
    CFArrayRef attrs=CMSampleBufferGetSampleAttachmentsArray(sample,true);
    bool key=!CFDictionaryContainsKey(CFArrayGetValueAtIndex(attrs,0),kCMSampleAttachmentKey_NotSync);
    if(key) {
        NSMutableData *config=[NSMutableData data];
        CMFormatDescriptionRef fmt=CMSampleBufferGetFormatDescription(sample);
        size_t count=1;
        for(size_t i=0;i<count;i++) {
            const uint8_t *p; size_t n; int lengthBytes;
            check(CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt,i,&p,&n,&count,&lengthBytes),"SPS/PPS");
            check(lengthBytes!=4,"NAL length");
            [config appendBytes:prefix length:4]; [config appendBytes:p length:n];
        }
        if(file) fwrite(config.bytes,1,config.length,file);
        else message(2,config.bytes,(uint32_t)config.length);
    }
    CMBlockBufferRef block=CMSampleBufferGetDataBuffer(sample);
    size_t n=CMBlockBufferGetDataLength(block);
    NSMutableData *payload=[NSMutableData dataWithLength:n+5];
    uint8_t *b=payload.mutableBytes;
    b[0]=frameFlags(key,refresh,change); uint32_t frame=htonl(idNum); memcpy(b+1,&frame,4);
    b+=5;
    check(CMBlockBufferCopyDataBytes(block,0,n,b),"copy sample");
    for(size_t i=0;i<n;) {
        check(n-i<4,"NAL header");
        uint32_t len; memcpy(&len,b+i,4); len=ntohl(len);
        check(!len || len>n-i-4,"NAL body");
        memcpy(b+i,prefix,4); i+=4+len;
    }
    if(file) fwrite(b,1,n,file);
    else message(3,payload.bytes,(uint32_t)payload.length);
}

static int sent, transmitted, acked, received;
static double times[8], totalMs, peakMs;
static bool receiveMessage(int timeout) {
    uint8_t data[64]; int n;
    int rc=libusb_bulk_transfer(usb,inEP,data,sizeof data,&n,timeout);
    if(rc==LIBUSB_ERROR_TIMEOUT) return false;
    check(rc,"USB input");
    checkStop();
    Input input={0};
    enum Reverse type=parseReverse(data,n,epoch,interactive,&input);
    double arrival=now();
    if(!acceptInput(type,input.sequence,interactive,acked,transmitted,sequence,arrival-lastPeer))
        deny(RETRY,"Invalid sequence, stale or malformed USB input");
    lastPeer=arrival;
    switch(type) {
        case ALIVE: return true;
        case TOUCH:
            sequence++;
            control(input,lastPeer);
            return true;
        case ACK: break;
        default: deny(RETRY,"Invalid response or stale USB session");
    }
    uint32_t idNum=input.sequence;
    if(!acked && daily) puts("LIVE");
    acked=idNum; received++;
    double ms=(now()-times[acked%8])*1000;
    totalMs+=ms; peakMs=MAX(peakMs,ms);
    return true;
}
int main(int argc,char **argv) {
 @autoreleasepool {
    setbuf(stdout,NULL);
    signal(SIGPIPE,SIG_IGN);
    daily=argc==2 && !strcmp(argv[1],"daily");
    desktop=daily || (argc==4 && !strcmp(argv[3],"desktop"));
    if(argc==2 && !strcmp(argv[1],"probe")) {
        lockDesktop();
        startDesktop(false);
        enum Change change;
        CVPixelBufferRelease(copyDesktopFrame(NULL,&change));
        stopDesktop();
        return 0;
    }
    if(!daily && ((argc!=3 && argc!=4) || (strcmp(argv[1],"start") && strcmp(argv[1],"listen") && strcmp(argv[1],"file")))) {
        fprintf(stderr,"video start|listen|file SECONDS [768|960|1404|desktop]\n"); return 2;
    }
    if(daily || argc==4) width=desktop ? 1404 : atoi(argv[3]);
    check(desktop && !strcmp(argv[1],"file"),"desktop needs USB");
    check(width!=768 && width!=960 && width!=1404,"width");
    height=width*4/3;
    int seconds=daily ? 0 : atoi(argv[2]);
    if(!daily) check(seconds<1 || seconds>3600,"duration");
    if(desktop) {
        if(daily) enableControlReporting();
        interactive=canControl();
        if(!CGPreflightScreenCaptureAccess() || (daily && !interactive))
            deny(ACCESS,"Enable screen recording and Accessibility for NoteP");
        if(!interactive) puts("View only: grant Accessibility and restart to enable touch");
        lockDesktop();
        signal(SIGTERM,interrupted);
        signal(SIGINT,interrupted);
        atexit(cancelControl);
    }
    FILE *file=NULL;
    if(!strcmp(argv[1],"file")) { file=fopen("sample.h264","wb"); check(!file,"open sample"); }
    else setup(!strcmp(argv[1],"start"));
    if(desktop) { checkAccess(); startDesktop(localPointer); }
    VTCompressionSessionRef session;
    NSDictionary *spec=@{(id)kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder:@YES};
    check(VTCompressionSessionCreate(NULL,width,height,kCMVideoCodecType_H264,(CFDictionaryRef)spec,
          NULL,NULL,encode,NULL,&session),"VideoToolbox");
    bool qualityMode=desktop && !getenv("NOTEP_LEGACY_RATE");
    NSDictionary *props=@{(id)kVTCompressionPropertyKey_RealTime:@YES,
        (id)kVTCompressionPropertyKey_AllowFrameReordering:@NO,
        (id)kVTCompressionPropertyKey_MaxKeyFrameInterval:@10,
        (id)kVTCompressionPropertyKey_ExpectedFrameRate:@10,
        (id)kVTCompressionPropertyKey_ProfileLevel:(id)kVTProfileLevel_H264_Baseline_AutoLevel};
    check(VTSessionSetProperties(session,(CFDictionaryRef)props),"encoder settings");
    if(qualityMode && VTSessionSetProperty(session,kVTCompressionPropertyKey_Quality,
                                          (CFNumberRef)@0.90)) qualityMode=false;
    if(!qualityMode) check(VTSessionSetProperty(session,kVTCompressionPropertyKey_AverageBitRate,
                       (CFNumberRef)(desktop ? @6000000 : @2000000)),"video bitrate");
    if(desktop) printf("Desktop quality: %s\n",qualityMode ? "0.90" : "6 Mbps");
    CVPixelBufferRef pixel=NULL;
    NSDictionary *opts=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    if(!desktop) check(CVPixelBufferCreate(NULL,width,height,kCVPixelFormatType_32BGRA,(CFDictionaryRef)opts,&pixel),"pixel buffer");
    uint32_t size[]={htonl(width),htonl(height),htonl(interactive)};
    if(!file) { message(1,size,sizeof size); streaming=true; }
    check(VTCompressionSessionPrepareToEncodeFrames(session),"prepare encoder");
    const char *mode=getenv("NOTEP_REFRESH");
    bool refresh=regalEnabled(desktop,mode);
    if(desktop) printf("Supplemental refresh: %s\n",refresh ? "REGAL" : "off");
    if(!desktop) draw(pixel,0); // Warm the font cache before starting the frame clock.
    if(daily) puts("Daily session active, no timer; 10 Hz reading, up to 20 Hz during drag");
    else printf("%dx%d %d fps for %d s\n",width,height,fps,seconds);
    double start=now(); lastPeer=start;
    Sampling stats={0};
    TouchPoint lastPointer={-1,-1};
    int pointerUpdates=0;
    bool trace=desktop && getenv("NOTEP_TRACE")!=NULL;
    int hz=desktop ? fps*2 : fps;
    int retries=0, extra=0;
    int64_t ticks=seconds*hz;
    for(int64_t tick=0;daily || tick<ticks || (desktop && sent>acked);tick++) @autoreleasepool {
        if(trace && tick && tick%hz==0)
            printf("second=%lld frames=%d ack=%d idle=%d skipped=%d followups=%d extra=%d retries=%d\n",
                   tick/hz,sent,acked,stats.suppressed,stats.skipped,stats.followUps,extra,retries);
        checkStop();
        if(interactive) {
            checkControl(now());
            if(tick%hz==0 && !canControl()) deny(ACCESS,"Accessibility permission revoked");
        }
        if(desktop && tick%hz==0 && !CGPreflightScreenCaptureAccess()) deny(ACCESS,"Screen permission revoked");
        bool draining=!daily && tick>=ticks;
        bool late=false;
        if(!file) {
            double wait=start+tick/(double)hz-now();
            // Poll during idle, too. Each cycle has a time and packet budget.
            for(int i=0;i<64 && wait>0 && pollInput(desktop,sent,acked);i++) {
                if(!receiveMessage(MAX(1,(int)(wait*1000)))) break;
                wait=start+tick/(double)hz-now();
            }
            wait=start+tick/(double)hz-now();
            if(wait>0) usleep((useconds_t)(wait*1e6));
            if(pollInput(desktop,sent,acked) && wait<=0) receiveMessage(1);
            if(desktop && now()-lastPeer>5) deny(RETRY,"Tablet heartbeat timeout");
            late=wait< -0.1;
        }
        int pending=file ? 0 : sent-acked;
        if(desktop && !draining && !sampleDesktop(tick,draggingSelection(),pending)) continue;
        double sampled=now();
        enum Change change=draining ? SAME : CHANGED;
        CVPixelBufferRef next=NULL;
        if(desktop && !draining && !late && pending<4) {
            next=copyDesktopFrame(pixel,&change);
            if(localPointer) {
                TouchPoint p=desktopPointer();
                if(p.x!=lastPointer.x || p.y!=lastPointer.y) {
                    uint32_t xy[]={htonl((uint32_t)p.x),htonl((uint32_t)p.y)};
                    message(16,xy,sizeof xy);
                    pointerUpdates++;
                    lastPointer=p;
                }
            }
        }
        enum Action action=sampleAction(&stats,pending,late,change,draining,sampled,times[(acked+1)%8]);
        if(action==ACK_TIMEOUT) {
            fprintf(stderr,"decoder ACK timeout sent=%d ack=%d unconfirmed=%d followups=%d\n",
                    sent,acked,sent-received,stats.followUps);
            return 1;
        }
        if(action==DONE) break;
        if(action==SKIP || action==WAIT_ACK) continue;
        if(action==SUPPRESS || action==NOP) {
            CVPixelBufferRelease(next);
            if(action==NOP) {
                message(0,NULL,0);
                stats.lastWrite=now();
            }
            continue;
        }
        if(draining) next=CVPixelBufferRetain(pixel);
        // Leave a slot after the IDR. RK3288 may wait for the next input before output.
        bool recover=!file && pending==2;
        sent++;
        times[sent%8]=sampled;
        if(desktop) {
            CVPixelBufferRelease(pixel);
            pixel=next;
        } else draw(pixel,sent);
        CMSampleBufferRef sample=picture(session,pixel,tick,hz,recover,qualityMode,&retries);
        if(desktop && tick%2 && action==CONTENT) extra++;
        sendFrame(sample,sent,refresh,change,file);
        transmitted=sent;
        stats.lastWrite=now();
        CFRelease(sample);
        if(sent%100==0) printf("sent=%d ack=%d skipped=%d suppressed=%d followups=%d mean=%.1fms peak=%.1fms\n",
            sent,acked,stats.skipped,stats.suppressed,stats.followUps,totalMs/MAX(1,received),peakMs);
    }
    if(file) fclose(file);
    else {
        while(acked<sent) check(!receiveMessage(4000),"final ACK");
        cancelControl();
        message(32,NULL,0);
        if(desktop) printf("localPointer=%d pointerUpdates=%d extra=%d retries=%d\n",
                           localPointer,pointerUpdates,extra,retries);
        printf("sent=%d decoded=%d unconfirmed=%d skipped=%d suppressed=%d followups=%d nops=%d fps=%.2f mean=%.1fms peak=%.1fms\n",
               sent,received,sent-received,stats.skipped,stats.suppressed,stats.followUps,stats.nops,received/(now()-start),totalMs/MAX(1,received),peakMs);
        libusb_release_interface(usb,0); libusb_close(usb); libusb_exit(NULL);
    }
    CVPixelBufferRelease(pixel);
    if(desktop) stopDesktop();
    VTCompressionSessionInvalidate(session); CFRelease(session);
 }
 return 0;
}
