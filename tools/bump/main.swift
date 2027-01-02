import Foundation
var g = SystemRandomNumberGenerator()
func r(_ a: Double,_ b: Double)->Double{Double.random(in:a...b,using:&g)}
typealias Hit=(t:Double,s:Double)
// readings of one device for some seconds. hits: short ringing pushes. walk: steps in the hand.
func knocks(_ secs:Double,_ hits:[Hit],walk:Bool=false,noise:Double=0.004)->[Knock]{
  var f=Feeler(),out:[Knock]=[];let ph=r(0,0.01),w=r(0,6)
  var t=ph
  while t<secs{
    var x=r(-noise,noise),y=r(-noise,noise),z = -1+r(-noise,noise)
    if walk{ x+=0.15*sin(2*Double.pi*1.9*t+w); z+=0.3*sin(2*Double.pi*1.9*t); let q=(t*1.9).truncatingRemainder(dividingBy:1)/1.9; if q<0.15{z+=0.25*exp(-q/0.03)*sin(2*Double.pi*18*q)}}
    for h in hits where t>=h.t && t<h.t+0.25{let q=t-h.t; y+=h.s*exp(-q/0.018)*cos(2*Double.pi*38*q)}
    if let k=f.feel(x,y,z,at:t){out.append(k)}
    t+=0.01}
  return out}
// a clock as the real one: wrong by up to a few ms
func find(_ me:Knock,_ all:[(String,[Knock])])->Partner.Found{var p=Partner();for (n,ks) in all{let d=r(0.002,0.015),e=r(-d,d);for k in ks{p.hear(from:n,Knock(time:k.time+e,strength:k.strength),doubt:d)}};return p.find(me)}
func pct(_ a:Int,_ n:Int)->String{String(format:"%5.1f%%",100*Double(a)/Double(n))}
let N=400
// The phone's knock as the page measured Sasha's: 1.3 to 2.5 g between two readings.
func sasha(_ secs:Double,_ t:Double)->[Knock]{while true{let k=knocks(secs,[(t,r(1.2,3.5))]);if let m=k.first(where:{abs($0.time-t)<0.06}),(1.3...2.5).contains(m.strength){return k}}}
for (name,a,b,touch) in [("as Sasha's: phone 1.3 to 2.5, pad 0.3",1.9,0.3,false),("pad 0.12 on a table",1.9,0.12,false),("pad touched just before",1.9,0.3,true)]{
 var ok=0;for _ in 0..<N{let t=r(3,4);let A=sasha(5,t),B=knocks(5,(touch ? [(t-r(0.01,0.25),0.09)]:[])+[(t+r(0,0.004),b*r(0.8,1.3))])
  if let m=A.first(where:{abs($0.time-t)<0.06}),case .one=find(m,[("B",B)]){ok+=1}};print("found:",name,pct(ok,N))}
var c=0;for _ in 0..<N{c+=knocks(10,(0..<12).map{_ in(r(0,10),r(0.2,0.7))}).filter{$0.strength>=Partner.hard}.count};print("handling the phone, called a knock per 10 s:",Double(c)/Double(N))
// both have to have chosen each other, as in the app
func mutual(_ who:String,_ all:[String:[Knock]],near t:Double)->String?{
 func pick(_ n:String)->String?{guard let k=all[n]!.first(where:{abs($0.time-t)<0.25}) else{return nil};if case .one(let m,_)=find(k,all.filter{$0.key != n}.map{($0.key,$0.value)}){return m};return nil}
 guard let m=pick(who),pick(m)==who else{return nil};return m}
func line(_ name:String,_ make:()->[String:[Knock]],_ t:Double,_ n:Int){var right=0,wrong=0;for _ in 0..<n{switch mutual("A",make(),near:t){case "B":right+=1;case nil:break;default:wrong+=1}};print(name,"right",pct(right,n),"wrong",pct(wrong,n),"nobody",pct(n-right-wrong,n))}
for d in [0.0,0.03,0.06,0.1,0.2]{line("two pairs \(Int(d*1000)) ms apart:",{["A":sasha(3,2),"B":knocks(3,[(2+r(0,0.004),0.5)]),"C":sasha(3,2+d),"D":knocks(3,[(2+d+r(0,0.004),0.5)])]},2,N)}
func hall(_ n:Int,_ t:Double)->[String:[Knock]]{var a:[String:[Knock]]=[:];for i in 0..<n{a["x\(i)"]=Double.random(in:0...1)<8/30.0 ? [Knock(time:r(0,8),strength:r(0.2,1.2))]:[]};return a}
for n in [0,20,100]{line("hall, \(n) others, each bumps something every 30 s:",{var a=hall(n,5);a["A"]=sasha(6,5);a["B"]=knocks(6,[(5+r(0,0.004),0.5)]);return a},5,300)}
for n in [1,20,100]{line("A puts the phone down alone among \(n):",{var a=hall(n,5);a["A"]=[Knock(time:5,strength:r(0.2,1.2))];return a},5,2000)}
