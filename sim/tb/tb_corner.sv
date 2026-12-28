`timescale 1ns/1ps
// Hostile / corner-case bench. One test group per run: +T=<group>. Every check failure is fatal.
module tb_corner;
reg aclk=0, aresetn=0; reg [7:0] rxd=0; reg rxv=0, txr=0; wire rxr,txv; wire [7:0] txd;
wire mv; wire [1:0] mp; wire [7:0] mt; reg [7:0] mr=0; reg ma=0;
ldpc_v16_pad_top dut(.aclk(aclk),.aresetn(aresetn),.host_rx_data(rxd),.host_rx_valid(rxv),.host_rx_ready(rxr),.host_tx_data(txd),.host_tx_valid(txv),.host_tx_ready(txr),
 .mem_valid(mv),.mem_phase(mp),.mem_tx(mt),.mem_rx(mr),.mem_ack(ma));
reg clk_en=1; always #50 if(clk_en) aclk=~aclk; else aclk=0;
integer T, seed, ackmode=1, gap=0, wd, checks=0, frames=0, resets=0; string dir,coeff;
// ---- external memory: ackmode 0 always, 1 random 2/3, 2 slow random, 3 never; badcoef corrupts the high coefficient byte
reg [7:0] llrm[0:26111], edgem[0:196991], cf[0:8191]; reg badcoef=0; reg w,rg; reg [17:0] ad; reg pend=0; reg [1:0] lastp; reg [7:0] lastt;
integer protoerr=0, oob=0;
always @(negedge aclk) begin
  ma <= mv===1'b1 && (ackmode==0 || (ackmode==1 && $urandom%3!=0) || (ackmode==2 && $urandom%12==0));
  mr <= (mv===1'b1 && mp==3 && !w) ? (rg ? (ad>=204800 ? (cf[ad-204800] | (badcoef && ad[0] ? 8'h80 : 8'h0)) : edgem[ad]) : llrm[ad]) : $urandom;
end
always @(posedge aclk) if (aresetn===1'b1) begin
  if (^{mv,rxr,txv}===1'bx) protoerr=protoerr+1;
  if (pend && mv!==1'b1) protoerr=protoerr+1;                       // request withdrawn before ack
  if (pend && (mp!==lastp || mt!==lastt)) protoerr=protoerr+1;       // request changed before ack
  pend<=mv&&!ma; lastp<=mp; lastt<=mt;
  if (mv&&ma) case(mp) 0: begin w<=mt[7]; rg<=mt[6]; ad[17:16]<=mt[1:0]; end 1: ad[15:8]<=mt; 2: ad[7:0]<=mt;
   3: begin if(rg? (ad>=196992 && !(ad>=204800 && ad<212992)) : ad>=26112) oob=oob+1; if(w) begin if(rg) begin if(ad>=196992) oob=oob+1; else edgem[ad]<=mt; end else llrm[ad]<=mt; end end endcase
end else pend<=0;
task die(input string s); begin $display("FAIL T=%0d seed=%0d: %s at %0t",T,seed,s,$time); $fatal(1); end endtask
task chk(input bit c,input string s); begin checks=checks+1; if(!c) die(s); end endtask
// host pins are driven by two workers, so each test only posts requests (keeps the bench small). Workers give up when reset falls.
reg sreq=0,sack=0,greq=0,gack=0,sok=0,gok=0; reg [7:0] sb=0,gb=0; integer sw=0,gw=0;
initial forever begin wait(sreq!=sack); if(gap>0) repeat($urandom%gap) @(negedge aclk); @(negedge aclk or negedge aresetn); if(aresetn) begin rxd=sb; rxv=1; end sw=0; @(posedge aclk or negedge aresetn);
  while(aresetn && rxr!==1 && sw<200000) begin @(posedge aclk or negedge aresetn); sw=sw+1; end sok=(sw<200000); if(aresetn) @(negedge aclk or negedge aresetn); rxv=0; rxd=$urandom; sack=sreq; end
initial forever begin wait(greq!=gack); if(gap>0) repeat($urandom%gap) @(negedge aclk); gw=0; @(posedge aclk or negedge aresetn);
  while(aresetn && txv!==1 && gw<200000) begin @(posedge aclk or negedge aresetn); gw=gw+1; end gok=(gw<200000); gb=txd;
  if(gok&&aresetn) repeat($urandom%4) begin @(posedge aclk or negedge aresetn); if(aresetn) chk(txv===1 && txd===gb,"tx changed under backpressure"); end
  if(aresetn) @(negedge aclk or negedge aresetn); if(aresetn) begin txr=1; @(posedge aclk or negedge aresetn); if(aresetn) @(negedge aclk or negedge aresetn); end txr=0; gack=greq; end
task send(input [7:0] b, output bit ok); begin sb=b; sreq=~sreq; wait(sack==sreq); ok=sok; end endtask
task recv(output [7:0] b, output bit ok); begin greq=~greq; wait(gack==greq); b=gb; ok=gok; end endtask
bit ok; reg [7:0] r;
task S(input [7:0] b); begin send(b,ok); chk(ok,"host input hung"); end endtask
task G(output [7:0] b); begin recv(b,ok); chk(ok,"host output hung"); chk((^b)!==1'bx,"X on host output"); end endtask
task wrs(input [7:0] a,input [31:0] d,input [3:0] st); begin S(1);S(a);S(st);S(d[7:0]);S(d[15:8]);S(d[23:16]);S(d[31:24]); G(r); chk(r==0,"write reply"); end endtask
task wr(input [7:0] a,input [31:0] d); wrs(a,d,15); endtask
reg [31:0] q; task rd(input [7:0] a); begin S(2);S(a);G(r);chk(r==0,"read reply");G(q[7:0]);G(q[15:8]);G(q[23:16]);G(q[31:24]); end endtask
task do_reset(input int cyc); begin @(negedge aclk); aresetn=0; rxv=0; txr=0; repeat(cyc) @(negedge aclk); aresetn=1; resets=resets+1; repeat(2) @(negedge aclk); end endtask
task defaults; begin rd(4);chk(q==0,"status after reset"); rd(8);chk(q==0,"BG after reset"); rd(12);chk(q==2,"Zc after reset"); rd(16);chk(q==10,"limit after reset"); rd(20);chk(q==0,"loaded after reset"); rd(24);chk(q==0,"iter after reset"); rd(28);chk(q==0,"outcount after reset"); end endtask
// ---- vectors
string nm[0:63]; int vb[0:63],vz[0:63],vl[0:63],vs[0:63],vi[0:63],vn[0:63]; int nv=0; reg [7:0] L[0:26111]; reg X[0:26111]; integer fd,k;
task load(input int v); begin $readmemh($sformatf("%s/v/%s.llr",dir,nm[v]),L,0,vn[v]-1); $readmemh($sformatf("%s/v/%s.expected",dir,nm[v]),X,0,vn[v]-1); end endtask
task cfg(input int v); begin wr(8,vb[v]-1); wr(12,vz[v]); wr(16,vl[v]); wr(0,1); rd(4); chk(q[0]==1,"not busy after start"); chk(q[4:1]==0,"flags not cleared by start"); end endtask
task beat(input [7:0] d,input bit last); begin S(last?4:3); S(d); G(r); chk(r==0,"LLR reply"); end endtask
task waitdone; begin q=0; k=0; while(!q[1] && k<6000000) begin rd(4); k=k+1; end chk(q[1],"never done"); end endtask
task drain(input int v); int j,e; begin j=0;e=0; while(j<vn[v]) begin S(5);G(r);chk(r[7:2]==0,"flags");if(r[0]) begin chk(r[1]==(j==vn[v]-1),"last flag"); G(r); chk(r=={7'd0,X[j]},"wrong decoded bit"); j=j+1; e=0; end else begin G(r); e=e+1; chk(e<2000,"no output"); end end
  S(5);G(r);chk(r==0,"extra output");G(r); rd(28);chk(q==vn[v],"out count"); rd(4); chk(q[0]==0,"busy after drain"); end endtask
task frame(input int v, input bit meddle); int j; begin load(v); cfg(v);
  for(j=0;j<vn[v];j++) beat(L[j],j==vn[v]-1);
  if(meddle) begin wr(8,$urandom); wr(12,$urandom); wr(16,1); wr(0,1); rd(8);chk(q==vb[v]-1,"BG changed while busy"); rd(12);chk(q==vz[v],"Zc changed while busy"); rd(16);chk(q==vl[v],"limit changed while busy"); end
  waitdone; chk(q[2]==vs[v]&&q[4]!=vs[v]&&!q[3],"success/limit/error flags"); rd(24); chk(q==vi[v],"iteration count"); rd(20);chk(q==vn[v],"loaded count"); drain(v); frames=frames+1; end endtask
function int pick(input string s); for(int i=0;i<nv;i++) if(nm[i]==s) return i; $fatal(1,"no vector"); endfunction
function bit legal(input int z); int s; begin legal=0; if(z>=2&&z<=384) begin s=z; while(s%2==0) s=s/2; legal = (s==1)||(s==3)||(s==5)||(s==7)||(s==9)||(s==11)||(s==13)||(s==15); if(s==1) legal=(z<=256); else if(s==3) legal=(z<=384); else if(s==5) legal=(z<=320); else if(s==7) legal=(z<=224); else if(s==9) legal=(z<=288); else if(s==11) legal=(z<=352); else if(s==13) legal=(z<=208); else if(s==15) legal=(z<=240); end end endfunction
int a,b,c,d; reg [31:0] e; reg [7:0] m8; reg [9:0] mz; reg mb;
initial begin
  void'($value$plusargs("T=%d",T)); void'($value$plusargs("S=%d",seed)); void'($value$plusargs("DIR=%s",dir)); void'($value$plusargs("COEFF=%s",coeff)); void'($urandom(seed));
  $readmemh(coeff,cf); fd=$fopen({dir,"/list.txt"},"r"); while($fscanf(fd,"%s %d %d %d %d %d %d\n",nm[nv],vb[nv],vz[nv],vl[nv],vs[nv],vi[nv],vn[nv])==7) nv++;
  for(a=0;a<196992;a++) edgem[a]=$urandom; for(a=0;a<26112;a++) llrm[a]=$urandom;      // memory powers up with garbage
  repeat(5) @(negedge aclk); do_reset(3); defaults;
  case(T)
  1: begin mb=0;mz=2;m8=10; for(a=0;a<400;a++) begin b=$urandom; e=$urandom; c=$urandom%4; d=$urandom;   // registers, byte strobes, bad addresses
       case(c) 0: begin wrs(8,e,d); if(d[0]) mb=e[0]; end 1: begin wrs(12,e,d); if(d[0]) mz[7:0]=e[7:0]; if(d[1]) mz[9:8]=e[9:8]; end 2: begin wrs(16,e,d); if(d[0]) m8=e[7:0]; end
       3: begin b[7:0]=b[7:0]|1; wrs(b,e,d); rd(b); chk(q==0,"bad address reads non-zero"); wrs(8'h20+(b[7:0]&8'hC0),e,15); wr(4,e); wr(20,e); wr(24,e); wr(28,e); end endcase
       rd(8);chk(q==mb,"BG");rd(12);chk(q==mz,"Zc");rd(16);chk(q==m8,"limit"); rd(4);chk(q==0,"status"); rd(0); chk(q==0,"control reads zero"); end end
  2: begin for(a=0;a<256;a++) if(a<1||a>5) begin S(a); G(r); chk(r==8'hFF,"bad opcode reply"); end S(5);G(r);chk(r==0,"pop idle flags");G(r);chk(r==0,"pop idle data"); defaults; wrs(0,0,15); wrs(0,1,14); rd(4); chk(q==0,"start without enable"); frame(pick("good_b1z2"),0); end
  3: for(a=0;a<1024;a++) begin wr(12,a); wr(8,a>>3); wr(0,1); rd(4); chk(q==legal(a),$sformatf("Zc %0d legal=%0d busy=%0d",a,legal(a),q)); if(q[0]) do_reset(2); end
  4: begin ackmode=seed%3; gap=(seed%2)?0:6; for(a=0;a<nv;a++) if(vl[a]<200) frame((a*7+seed)%nv < nv && vl[(a*7+seed)%nv]<200 ? (a*7+seed)%nv : a, $urandom); end   // back to back, no reset between frames
  5: for(a=0;a<150;a++) begin ackmode=$urandom%3; b=pick(($urandom%2)?"good_b1z2":"good_b2z2"); load(b);      // reset at a random moment, random phase, then full decode
       fork begin: fr cfg(b); for(c=0;c<vn[b];c++) beat(L[c],c==vn[b]-1); waitdone; drain(b); end
            begin repeat($urandom%((a%3==0)?40:(a%3==1)?6000:45000)) @(posedge aclk); #($urandom%100); aresetn=0; end join_any
       disable fork; #1; aresetn=0; rxv=0; txr=0; #($urandom%300+200); aresetn=1; resets++; pend=0; repeat(3) @(negedge aclk); wait(sack==sreq && gack==greq); ackmode=1; defaults; if(a%5==0) frame(b,0); end
  6: begin b=pick("good_b2z2"); load(b); for(a=0;a<40;a++) begin c=(a<5)?a:$urandom%(vn[b]-1); cfg(b); for(d=0;d<=c;d++) beat(L[d],d==c); waitdone; chk(q[3]&&!q[0]&&!q[2],"early end not flagged"); if(a%8==0) frame(b,0); end   // packet too short / too long
       cfg(b); for(d=0;d<vn[b];d++) beat(L[d],0); waitdone; chk(q[3]&&!q[0],"missing end not flagged"); frame(b,1); end
  7: begin b=pick("good_b1z2"); load(b); badcoef=1; cfg(b); for(d=0;d<vn[b];d++) beat(L[d],d==vn[b]-1); waitdone; chk(q[3]&&!q[2],"bad coefficient not flagged"); $display("NOTE after bad coefficient status=%b (busy stays set: %0d)",q[4:0],q[0]); wr(0,1); rd(4); $display("NOTE restart without reset: status=%b",q[4:0]); badcoef=0; do_reset(2); defaults; frame(b,0); end
  8: begin S(3); S(8'h55); recv(r,ok); $display("NOTE stray LLR byte while idle: reply=%0d (0 = host port waits until reset)",ok); do_reset(2); defaults; frame(pick("good_b2z2"),0); end
  9: begin b=pick("good_b1z2"); load(b); cfg(b); for(d=0;d<vn[b];d++) beat(L[d],d==vn[b]-1); ackmode=3; repeat(20000) @(posedge aclk); rd(4); chk(q[0]&&!q[1],"status during memory stall"); ackmode=1; waitdone; drain(b);   // memory stalls, then stopped clock mid-decode
       cfg(b); for(d=0;d<vn[b];d++) beat(L[d],d==vn[b]-1); repeat(5) begin repeat($urandom%3000) @(negedge aclk); clk_en=0; #50000; clk_en=1; end waitdone; rd(24); chk(q==vi[b],"iterations after clock stops"); drain(b); end
  10: begin ackmode=0; frame(pick("lim255_b1"),0); frame(pick("lim255_b2"),1); end
  endcase
  chk(protoerr==0,"memory/host handshake broken or X"); chk(oob==0,"address out of range");
  $display("PASS T=%0d seed=%0d checks=%0d frames=%0d resets=%0d",T,seed,checks,frames,resets); $finish;
end
endmodule
