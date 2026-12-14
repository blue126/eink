package local.notep.aoacheck;
import android.app.*;
import android.os.*;
import android.content.*;
import android.hardware.usb.*;
import android.view.*;
import android.widget.*;
import android.graphics.Color;
import java.io.*;
import java.util.Arrays;
import java.security.*;
public class Main extends Activity {
 UsbManager um; TextView status; ParcelFileDescriptor fd;
 volatile boolean active;
 static final String AUTH="local.notep.aoacheck.USB";
 BroadcastReceiver recv=new BroadcastReceiver(){public void onReceive(Context c,Intent i){
  if(UsbManager.ACTION_USB_ACCESSORY_DETACHED.equals(i.getAction())) {end();show("连接已断开");} else probe(false);
 }};
 public void onCreate(Bundle b){
  super.onCreate(b);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  um=(UsbManager)getSystemService(USB_SERVICE);
  status=new TextView(this);status.setTextSize(24);status.setGravity(Gravity.CENTER);status.setTextColor(Color.BLACK);status.setBackgroundColor(Color.WHITE);
  status.setOnClickListener(new View.OnClickListener(){public void onClick(View v){probe(true);}});
  setContentView(status); IntentFilter f=new IntentFilter(AUTH);f.addAction(UsbManager.ACTION_USB_ACCESSORY_DETACHED);registerReceiver(recv,f);
 }
 protected void onResume(){super.onResume();probe(false);}
 protected void onNewIntent(Intent i){super.onNewIntent(i);setIntent(i);probe(false);}
 void end(){active=false;if(fd!=null)try{fd.close();}catch(Exception e){}fd=null;}
 protected void onDestroy(){unregisterReceiver(recv);end();super.onDestroy();}
 void show(final String line){android.util.Log.i("NotePCheck",line);runOnUiThread(new Runnable(){public void run(){status.setText("NoteP  /  USB AOA\n\n"+line);}});}
 void probe(boolean ask){
  if(active)return;
  UsbAccessory[] list=um.getAccessoryList();
  if(list==null||list.length==0){show("等待 Mac 切换 USB 配件模式\n连接后若无提示，轻点此处");return;}
  UsbAccessory a=list[0];
  if(!"NoteP Lab".equals(a.getManufacturer())||!"AOA Check".equals(a.getModel())){show("配件不匹配");return;}
  if(!um.hasPermission(a)){
   show("轻点此处允许访问 USB 配件");
   if(ask)um.requestPermission(a,PendingIntent.getBroadcast(this,0,new Intent(AUTH).setPackage(getPackageName()),0));
   return;
  }
  try{
   end();fd=um.openAccessory(a);if(fd==null)throw new IOException("openAccessory");
   active=true;final FileDescriptor d=fd.getFileDescriptor();
   new Thread(new Runnable(){public void run(){try{transfer(d);}catch(Exception e){if(active)show("传输中断 "+e+"\n轻点重试");}finally{active=false;}}}).start();
  }catch(Exception e){show("打开失败 "+e);}
 }
 static byte[] hash(byte[] b,int n)throws Exception{MessageDigest h=MessageDigest.getInstance("SHA-256");h.update(b,0,n);return h.digest();}
 static void check(boolean ok)throws IOException{if(!ok)throw new IOException("data mismatch");}
 static void read(InputStream i,byte[] b,int n)throws Exception{int a=i.read(b);check(a==n);}
 void transfer(FileDescriptor d)throws Exception{
  FileInputStream i=new FileInputStream(d); FileOutputStream o=new FileOutputStream(d);
  byte[] b=new byte[16384];SecureRandom rng=new SecureRandom();
  show("已打开配件接口，等待双向校验");o.write(new byte[]{78,80,65,49});
  int total=0;int[] sizes={127,1021,4093,8191,16381};
  for(int j=0;j<40;j++){
   int n=sizes[j%5];read(i,b,n);
   byte[] h=hash(b,n-32);
   check(b[0]==77&&b[1]==j&&Arrays.equals(h,Arrays.copyOfRange(b,n-32,n)));
   byte[] a=new byte[n];rng.nextBytes(a);a[0]=84;a[1]=(byte)j;System.arraycopy(h,0,a,2,32);
   byte[] reply=hash(a,n-32);System.arraycopy(reply,0,a,n-32,32);o.write(a);
   read(i,b,34);check(b[0]==65&&b[1]==j&&Arrays.equals(reply,Arrays.copyOfRange(b,2,34)));
   o.write(new byte[]{68,(byte)j});total+=n;
  }
  show("双向校验通过  40 / 40\n每方向测试帧共 "+total+" 字节\nSHA-256 全部匹配");
 }
}
