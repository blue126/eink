#include <libusb.h>
#include <CommonCrypto/CommonDigest.h>
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
static libusb_device_handle *h;
static int epin,epout;
static void fail(const char *m,int r){fprintf(stderr,"%s: %s (%d)\n",m,r<0?libusb_error_name(r):"unexpected result",r);exit(1);}
static int match(libusb_device *d, int acc){
 struct libusb_device_descriptor desc;
 if(libusb_get_device_descriptor(d,&desc))return 0;
 return acc?(desc.idVendor==0x18d1 && (desc.idProduct==0x2d00||desc.idProduct==0x2d01)):(desc.idVendor==0x2207&&desc.idProduct==0x0011);
}
static int acquire(int acc) {
 libusb_device **devs; ssize_t n=libusb_get_device_list(NULL,&devs);
 if(n<0)fail("USB list",(int)n);
 libusb_device *dev=NULL;
 for(int i=0;i<n;i++)if(match(devs[i],acc)){
  if(dev)fail("ambiguous devices",2);
  dev=devs[i];
 }
 if(dev){
  int rc=libusb_open(dev,&h); if(rc)fail("open",rc);
  struct libusb_device_descriptor ds;libusb_get_device_descriptor(dev,&ds);
  uint8_t p[8];int cnt=libusb_get_port_numbers(dev,p,8);
  printf("USB %04x:%04x bus %d path",ds.idVendor,ds.idProduct,libusb_get_bus_number(dev));
  for(int j=0;j<cnt;j++)printf(".%u",p[j]);printf("\n");
 }
 libusb_free_device_list(devs,1);return dev!=NULL;
}
static void switch_usb(void){
 if(!acquire(0))fail("NoteP not present",0);
 unsigned char model[100]={0},ver[2]={0};
 struct libusb_device_descriptor ds;libusb_get_device_descriptor(libusb_get_device(h),&ds);
 int rc=libusb_get_string_descriptor_ascii(h,ds.iProduct,model,sizeof(model));
 if(rc<0||strcmp((char*)model,"NoteP"))fail("unexpected product",rc);
 rc=libusb_control_transfer(h,0xc0,51,0,0,ver,2,2000);
 if(rc!=2||ver[0]!=2||ver[1])fail("AOA version",rc);
 puts("NoteP GET_PROTOCOL=2");
 const char *s[]={"NoteP Lab","AOA Check","Local USB round trip","1.0","","NoteP-USB-Check"};
 for(int j=0;j<6;j++){if(j==4)continue;
  int len=(int)strlen(s[j])+1;rc=libusb_control_transfer(h,0x40,52,0,j,(unsigned char*)s[j],len,2000);
  if(rc!=len)fail("accessory description",rc);
 }
 rc=libusb_control_transfer(h,0x40,53,0,0,NULL,0,2000);
 printf("ACCESSORY_START=%d\n",rc);libusb_close(h);h=NULL;
}
static void endpoints(void){
 struct libusb_config_descriptor *cfg=NULL;int rc=libusb_get_active_config_descriptor(libusb_get_device(h),&cfg);
 if(rc||!cfg)fail("get config",rc);
 for(int j=0;j<cfg->bNumInterfaces;j++){
  const struct libusb_interface_descriptor *d=cfg->interface[j].altsetting;
  printf("interface %u class %02x/%02x/%02x\n",d->bInterfaceNumber,d->bInterfaceClass,d->bInterfaceSubClass,d->bInterfaceProtocol);
  if(d->bInterfaceNumber!=0||d->bInterfaceClass!=255||d->bInterfaceSubClass==0x42)continue;
  for(int k=0;k<d->bNumEndpoints;k++){const struct libusb_endpoint_descriptor *e=&d->endpoint[k];
   if((e->bmAttributes&3)==2){if(e->bEndpointAddress&128)epin=e->bEndpointAddress;else epout=e->bEndpointAddress;}
  }
 }
 libusb_free_config_descriptor(cfg);
 if(!epin||!epout)fail("no accessory bulk endpoints",0);
 rc=libusb_claim_interface(h,0);if(rc)fail("claim AOA",rc);
 printf("Claimed AOA interface 0, IN=%02x OUT=%02x\n",epin,epout);
}
static void io(int ep,unsigned char *b,int n,int timeout){
 int size=0,rc=libusb_bulk_transfer(h,ep,b,n,&size,timeout);
 if(rc||size!=n){fprintf(stderr,"ep %02x %d/%d ",ep,size,n);fail("bulk",rc);}
}
static void run(void){
 unsigned char b[16384],digest[32],rx[32];
 int lens[]={127,1021,4093,8191,16381};int total=0;
 puts("Waiting for permission and tablet ready message");
 io(epin,b,4,150000);if(memcmp(b,"NPA1",4)) fail("bad hello",0);
 puts("Tablet HELLO verified");
 uint64_t start=clock_gettime_nsec_np(CLOCK_MONOTONIC);
 for(int j=0;j<40;j++){
  int n=lens[j%5];arc4random_buf(b,n);b[0]='M';b[1]=j;CC_SHA256(b,n-32,digest);memcpy(b+n-32,digest,32);
  io(epout,b,n,5000);io(epin,b,n,5000);CC_SHA256(b,n-32,rx);
  if(b[0]!='T'||b[1]!=j||memcmp(b+2,digest,32)||memcmp(rx,b+n-32,32))fail("response hash",j);
  b[0]='A';b[1]=j;memcpy(b+2,rx,32);io(epout,b,34,5000);io(epin,b,2,5000);
  if(b[0]!='D'||b[1]!=j)fail("bad receipt",j);
  total+=n;
  if(j<5||j%5==4) printf("round=%d size=%d verified\n",j+1,n);
 }
 printf("PASS 40/40, sample frame bytes per direction=%d, elapsed=%.3f s\n",total,(clock_gettime_nsec_np(CLOCK_MONOTONIC)-start)/1e9);
}
int main(int argc,char **argv){
 setbuf(stdout,NULL);if(argc!=2)return 2;
 if(libusb_init(NULL))return 3;
 if(!strcmp(argv[1],"start"))switch_usb();
 else if(strcmp(argv[1],"listen"))return 4;
 for(int i=0;i<80&&!acquire(1);i++)usleep(250000);
 if(!h)fail("no accessory found",0);
 endpoints();run();libusb_release_interface(h,0);libusb_close(h);libusb_exit(NULL);return 0;
}
