#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <arpa/inet.h>

enum { DOWN=1, MOVE, UP, CANCEL, HOLD };
enum Gesture { REST, PENDING, VERTICAL, HORIZONTAL, DRAGGING, AMBIGUOUS };
enum Effect { NOTHING, BEGIN, CLICK, WHEEL, PAGE, GRAB, DRAG, FINISH };
typedef struct { int x,y; } TouchPoint;
typedef struct {
    enum Gesture state;
    TouchPoint first,last;
    int elapsed;
    double began,seen;
} GestureState;

static inline TouchPoint mapped(TouchPoint p,int left,int top) {
    return (TouchPoint){left+p.x/2,top+p.y/2};
}
static inline bool validPoint(TouchPoint p) {
    return p.x>=0 && p.x<1404 && p.y>=0 && p.y<1872;
}
// Cursor positions outside this display are never transmitted.
static inline TouchPoint pointerPosition(double x,double y,double left,double top) {
    double u=x-left,v=y-top;
    if(!(u>=0 && u<702 && v>=0 && v<936)) return (TouchPoint){-1,-1};
    return (TouchPoint){(int)(u*2),(int)(v*2)};
}

// Filter jitter in native pixels. Axis and drag decisions are latched until UP.
static inline enum Effect gesture(GestureState *g,int action,TouchPoint p,int ms,double now,int *delta) {
    *delta=0;
    if(action==DOWN && validPoint(p) && ms==0 && !g->state) {
        *g=(GestureState){PENDING,p,p,0,now,now};
        return BEGIN;
    }
    if(!g->state) return NOTHING;
    if(action==CANCEL || action<DOWN || action>HOLD || action==DOWN ||
       !validPoint(p) || now-g->seen>1.5 || ms>60000 || ms<0 ||
       now-g->began>ms*.001+.6 || (action!=HOLD && ms<g->elapsed)) {
        g->state=REST;
        return FINISH;
    }
    g->seen=now;
    if(action==HOLD && (g->state!=PENDING || ms<500)) return NOTHING;
    if(action==HOLD) {
        g->state=DRAGGING;
        return GRAB;
    }
    g->elapsed=ms;
    int dx=p.x-g->first.x, dy=p.y-g->first.y;
    enum Effect effect=NOTHING;
    if(g->state==PENDING && (abs(dx)>=20 || abs(dy)>=20)) {
        if(ms>=500) { g->state=DRAGGING; effect=GRAB; }
        else if(abs(dy)*2>=abs(dx)*3) g->state=VERTICAL;
        else if(abs(dx)*2>=abs(dy)*3) g->state=HORIZONTAL;
        else g->state=AMBIGUOUS;
    }
    switch(g->state) {
        case VERTICAL:
            *delta=p.y/2-g->last.y/2;
            if(*delta) effect=WHEEL;
            break;
        case HORIZONTAL:
            if(abs(dy)*2>abs(dx)) g->state=AMBIGUOUS;
            else if(action==UP && abs(dx)>=100) { *delta=dx<0 ? 1 : -1; effect=PAGE; }
            break;
        case DRAGGING:
            if(effect!=GRAB && (dx || dy || g->last.x!=p.x || g->last.y!=p.y)) effect=DRAG;
            break;
        case PENDING:
            if(action==UP) effect=ms<500 ? CLICK : GRAB;
            break;
        default: break;
    }
    if(g->state!=PENDING) g->last=p;
    if(action==UP) {
        g->state=REST;
        if(effect==NOTHING) effect=FINISH;
    }
    return effect;
}

// One accessory write per reverse message, always shorter than one USB packet.
enum Reverse { INVALID, ACK, TOUCH, ALIVE, READY };
typedef struct {
    uint32_t sequence;
    int action;
    TouchPoint p;
    int ms;
} Input;
static inline uint32_t word(const uint8_t *p) {
    uint32_t n; memcpy(&n,p,4); return ntohl(n);
}
static inline enum Reverse parseReverse(const uint8_t *b,int n,uint32_t session,bool touch,Input *event) {
    if(n<6 || b[0]!=90 || word(b+2)!=(uint32_t)(n-6)) return INVALID;
    if(b[1]==11 && n==50 && word(b+6)==1404 && word(b+10)==1872 &&
       !memcmp(b+34,"NPT2",4) && word(b+38)==session) return READY;
    if(n<10 || !session || word(b+6)!=session) return INVALID;
    if(b[1]==12 && n==14) {
        event->sequence=word(b+10);
        return ACK;
    }
    if(b[1]==15 && n==10) return ALIVE;
    if(b[1]!=14 || n!=30 || !touch) return INVALID;
    *event=(Input){word(b+10),(int)word(b+14),{(int)word(b+18),(int)word(b+22)},(int)word(b+26)};
    if(!validPoint(event->p) || event->action<DOWN || event->action>HOLD ||
       event->ms<0 || event->ms>60000) return INVALID;
    return TOUCH;
}

static inline bool pollInput(bool desktop,int sent,int acked) {
    return desktop || sent>acked;
}
static inline bool acceptInput(enum Reverse type,uint32_t id,bool interactive,
                               uint32_t acked,uint32_t sent,uint32_t sequence,double gap) {
    if(interactive && gap>2.5) return false;
    if(type==ACK) return id>acked && id<=sent;
    if(type==TOUCH) return interactive && acked>0 && id==sequence+1;
    return type==ALIVE;
}
static inline bool targetMatches(bool startHit,bool endHit,bool needsFocus,
                                 bool focusedWindow,bool foreground) {
    return startHit && endHit && (!needsFocus || (focusedWindow && foreground));
}
typedef struct { int pid,x,y; } HeldMouse;
static inline bool takeRelease(HeldMouse *held,HeldMouse *last) {
    if(held->pid<=0) return false;
    *last=*held;
    held->pid=0;
    return true;
}
