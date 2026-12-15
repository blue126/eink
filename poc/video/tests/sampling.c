#include "../sampling.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    int ordinary=0,drag=0,congested=0;
    for(int i=0;i<20;i++){
        ordinary+=sampleDesktop(i,false,0);
        drag+=sampleDesktop(i,true,1);
        congested+=sampleDesktop(i,true,2);
    }
    assert(ordinary==10 && drag==20 && congested==10);
    uint8_t old[100][404]={0}, current[100][408]={0};
    old[0][400]=17;
    current[99][407]=9;
    assert(compareBGRA(*old,404,*current,408,100,100)==SAME);
    current[99][398]=1;
    assert(compareBGRA(*old,404,*current,408,100,100)==MINOR);
    memset(current[1],255,48*4);
    enum Change minor=compareBGRA(*old,404,*current,408,100,100);
    assert(minor==MINOR); // 49 pixels
    current[1][48*4]=1;
    enum Change page=compareBGRA(*old,404,*current,408,100,100);
    assert(page==CHANGED); // 50 pixels
    Sampling s={0};
    for(int i=0;i<60;i++) {
        enum Action action=sampleAction(&s,0,false,SAME,false,i*.1,0);
        if(i && !(i%10)) {
            assert(action==NOP);
            s.lastWrite=i*.1;
        } else assert(action==SUPPRESS);
    }
    assert(s.nops==5 && s.suppressed==60 && s.followUps==0);
    assert(sampleAction(&s,4,false,page,false,6,5)==SKIP);
    assert(sampleAction(&s,2,true,page,false,6,5)==SKIP);
    assert(sampleAction(&s,0,false,page,false,6,0)==CONTENT);
    s.lastWrite=6.5; // 500 ms to encode/send the frame sampled at t=6
    assert(sampleAction(&s,1,false,SAME,false,6.699,6)==SUPPRESS);
    assert(sampleAction(&s,1,false,SAME,false,6.7,6)==FOLLOW_UP);
    s.lastWrite=7;
    assert(sampleAction(&s,2,false,SAME,true,7.199,6)==WAIT_ACK);
    assert(sampleAction(&s,2,false,SAME,true,7.2,6)==FOLLOW_UP);
    s.lastWrite=7.5;
    assert(sampleAction(&s,3,false,SAME,true,7.7,6)==FOLLOW_UP);
    s.lastWrite=8;
    assert(sampleAction(&s,4,false,SAME,true,8.5,6)==WAIT_ACK);
    assert(sampleAction(&s,1,false,SAME,true,9.999,6)==WAIT_ACK);
    assert(sampleAction(&s,1,false,SAME,true,10,6)==ACK_TIMEOUT);
    assert(sampleAction(&s,0,false,SAME,true,10,6)==DONE);
    assert(s.followUps==3 && s.skipped==2 && s.suppressed==61);
    assert(sampleAction(&s,1,false,page,false,10,9)==CONTENT);
    assert(sampleAction(&s,1,false,SAME,false,10.3,9)==FOLLOW_UP);

    bool regal=regalEnabled(true,"regal");
    assert(regal && !regalEnabled(true,"other") && !regalEnabled(false,"regal"));
    printf("%u %u %u %u\n",frameFlags(true,regalEnabled(true,NULL),page),
           frameFlags(false,regal,minor),frameFlags(true,regal,page),frameFlags(false,regal,SAME));
}
