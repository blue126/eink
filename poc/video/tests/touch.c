#include <assert.h>
#include <stdio.h>
#include "../touch.h"
#include "../daily.h"

static void reverseTraffic(void) {
    enum Reverse expected[]={READY,ACK,ALIVE,TOUCH,ACK,TOUCH};
    GestureState g={0};
    int delta,acks=0;
    for(int i=0;i<6;i++) {
        uint8_t b[64];
        assert(fread(b,1,6,stdin)==6);
        int n=word(b+2);
        assert(n>0 && n<=58 && fread(b+6,1,n,stdin)==(size_t)n);
        Input input={0};
        assert(parseReverse(b,6+n,41,true,&input)==INVALID);
        assert(parseReverse(b,5+n,42,true,&input)==INVALID);
        assert(parseReverse(b,6+n,42,true,&input)==expected[i]);
        if(expected[i]==READY) assert(word(b+42)&1);
        if(expected[i]==READY) continue;
        if(i==3) assert(pollInput(true,acks,acks) && !pollInput(false,acks,acks));
        assert(!acceptInput(expected[i],input.sequence,true,acks,2,i==5,3));
        assert(acceptInput(expected[i],input.sequence,true,acks,2,i==5,.1));
        if(expected[i]==ACK) {
            assert(input.sequence==(uint32_t)++acks);
            assert(!acceptInput(ACK,input.sequence,true,acks,2,0,.1));
            assert(!acceptInput(ACK,3,true,acks,2,0,.1));
        }
        if(expected[i]!=TOUCH) continue;
        assert(!acceptInput(TOUCH,input.sequence,true,acks,2,input.sequence,.1));
        assert(!acceptInput(TOUCH,input.sequence,true,0,2,input.sequence-1,.1));
        assert(parseReverse(b,6+n,42,false,&input)==INVALID);
        assert(input.p.x==1403 && input.p.y==1871);
        assert(input.sequence==(i==3 ? 1 : 2));
        assert(gesture(&g,input.action,input.p,input.ms,6+input.ms*.001,&delta)==
               (i==3 ? BEGIN : CLICK));
        b[18]=255;
        assert(parseReverse(b,6+n,42,true,&input)==INVALID);
    }
    assert(getchar()==EOF && !g.state && acks==2);
}
static void gestures(void) {
    GestureState g={0};
    int d;
    TouchPoint center={702,936};
    for(int x=-702;x<=702;x+=702) for(int y=-936;y<=936;y+=936) {
        TouchPoint targets[]={{0,0},{0,1871},{1403,0},{1403,1871},{702,936}};
        for(int i=0;i<5;i++) {
            TouchPoint p=targets[i], pos=mapped(p,x,y);
            TouchPoint cursor=pointerPosition(x+p.x*.5,y+p.y*.5,x,y);
            assert(cursor.x==p.x && cursor.y==p.y);
            assert(pos.x==x+(i==4 ? 351 : i>=2 ? 701 : 0));
            assert(pos.y==y+(i==4 ? 468 : i%2 ? 935 : 0));
            assert(gesture(&g,DOWN,p,0,0,&d)==BEGIN);
            assert(gesture(&g,UP,p,80,.08,&d)==CLICK);
            assert(gesture(&g,UP,p,90,.09,&d)==NOTHING);
        }
    }
    assert(!validPoint(pointerPosition(0,0,-702,0)));
    assert(!validPoint(pointerPosition(-351,936,-702,0)));
    assert(!validPoint(pointerPosition(-703,40,-702,0)));
    assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
    assert(gesture(&g,HOLD,center,499,.499,&d)==NOTHING);
    assert(gesture(&g,HOLD,center,500,.5,&d)==GRAB);
    assert(gesture(&g,HOLD,center,850,.85,&d)==NOTHING);
    assert(gesture(&g,MOVE,(TouchPoint){706,938},945,.945,&d)==DRAG);
    assert(gesture(&g,UP,center,980,.98,&d)==DRAG && !g.state);
    assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
    assert(gesture(&g,HOLD,center,500,.5,&d)==GRAB);
    assert(gesture(&g,UP,center,580,.58,&d)==FINISH && !g.state);
    assert(gesture(&g,DOWN,center,0,1,&d)==BEGIN);
    assert(gesture(&g,UP,center,501,1.501,&d)==GRAB && !g.state);
    assert(gesture(&g,DOWN,(TouchPoint){-1,0},0,0,&d)==NOTHING);
    for(int direction=-1;direction<=1;direction+=2) {
        TouchPoint p={702+direction*120,936};
        assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
        assert(gesture(&g,MOVE,p,100,.1,&d)==NOTHING);
        assert(gesture(&g,UP,p,200,.2,&d)==PAGE && d==-direction);
        assert(gesture(&g,UP,p,300,.3,&d)==NOTHING);
        p=(TouchPoint){702,936+direction*120};
        assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
        assert(gesture(&g,MOVE,p,100,.1,&d)==WHEEL && d==direction*60);
        assert(gesture(&g,UP,center,200,.2,&d)==WHEEL && d==-direction*60 && !g.state);
    }
    TouchPoint diagonal={820,1060};
    assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
    assert(gesture(&g,MOVE,diagonal,100,.1,&d)==NOTHING);
    assert(gesture(&g,UP,center,150,.15,&d)==FINISH);
    for(int cancel=0;cancel<3;cancel++) {
        assert(gesture(&g,DOWN,center,0,0,&d)==BEGIN);
        assert(gesture(&g,HOLD,center,350,.35,&d)==NOTHING);
        assert(gesture(&g,MOVE,diagonal,520,.52,&d)==GRAB);
        if(cancel==0) assert(gesture(&g,UP,diagonal,620,.62,&d)==DRAG);
        if(cancel==1) assert(gesture(&g,CANCEL,diagonal,0,.62,&d)==FINISH);
        if(cancel==2) assert(gesture(&g,MOVE,diagonal,2000,2.2,&d)==FINISH);
        assert(!g.state && gesture(&g,UP,diagonal,3000,3,&d)==NOTHING);
    }
}
static void isolation(void) {
    assert(targetMatches(true,true,false,false,false)); // tap may focus
    assert(!targetMatches(false,true,false,true,true)); // no original window
    assert(!targetMatches(true,false,false,true,true)); // different hit
    assert(!targetMatches(true,true,true,false,true)); // other window of same app
    assert(!targetMatches(true,true,true,true,false)); // inactive app
    assert(targetMatches(true,true,true,true,true));
    HeldMouse held={0}, release={0};
    assert(!takeRelease(&held,&release));
    held=(HeldMouse){123,-10,100};
    assert(takeRelease(&held,&release) && release.pid==123 && release.x==-10);
    assert(!takeRelease(&held,&release));
    for(size_t n=1;n<32780;n++) {
        for(size_t left=n;left>0;) {
            int size=fragmentLength(left);
            assert(size>0 && size<=16383 && size%512 && size!=10 && (size_t)size<=left);
            left-=size;
        }
    }
}
static void daily(void) {
    bool accessory;
    // NoteP /init.rk30board.usb.rc: MTP and accessory IDs differ with USB debugging.
    assert(candidate(0x2207,0x000f,&accessory) && !accessory);
    assert(candidate(0x2207,0x0011,&accessory) && !accessory);
    assert(!candidate(0x2207,0x0006,&accessory)); // adb only
    assert(!candidate(0x2207,0x0002,&accessory)); // PTP
    assert(!candidate(0x18d1,0x000f,&accessory));
    assert(candidate(0x18d1,0x2d00,&accessory) && accessory);
    assert(candidate(0x18d1,0x2d01,&accessory) && accessory);
    assert(!candidate(0x18d1,0x2d02,&accessory));
    assert(selectCandidate(false,0x18d1,0x2d01,&accessory)==1);
    assert(selectCandidate(false,0x2207,0x000f,&accessory)==1 && !accessory);
    assert(selectCandidate(true,0x2207,0x000f,&accessory)==AMBIGUOUS_DEVICE);
    assert(selectCandidate(true,0x2207,0x0011,&accessory)==AMBIGUOUS_DEVICE);
    assert(selectCandidate(true,0x2207,0x5555,&accessory)==0);
    char digest[65]={0}, next[65]={0};
    memset(digest,'a',64);
    memset(next,'b',64);
    assert(!approved(NULL,digest) && !approved("",digest));
    assert(!approved(digest,next) && approved(digest,digest));
    Device before={1,{2,3},2,"abc"}, after=before;
    assert(sameUSB(&before,&after));
    after.ports[1]=4;
    assert(!sameUSB(&before,&after));
    after=before;
    after.serial[0]='x';
    assert(!sameUSB(&before,&after));
    Supervisor s={.enabled=true};
    assert(!eligible(s,false,false)); // permission refusal
    assert(eligible(s,false,true) && !eligible(s,true,true));
    s.asleep=true;
    assert(!eligible(s,false,true));
    s.inactive=true;
    s.asleep=false; // wake while session is still inactive
    assert(!eligible(s,false,true));
    s.asleep=true;
    s.inactive=false; // active notification before wake
    assert(!eligible(s,false,true));
    s.stopping=true;
    s.asleep=false;
    assert(!eligible(s,true,true) && !eligible(s,false,true));
    s.stopping=false; // old process reaped
    assert(eligible(s,false,true));
    int delays[]={1,2,4,8,8,8};
    for(unsigned i=0;i<sizeof delays/sizeof delays[0];i++) assert(retryDelay(&s)==delays[i]);
    s.enabled=false;
    assert(!eligible(s,false,true));
}
int main(void) {
    isolation();
    gestures();
    reverseTraffic();
    daily();
    puts("Touch, mixed USB traffic and recovery tests passed");
}
