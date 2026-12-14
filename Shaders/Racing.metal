#include <metal_stdlib>
using namespace metal;
struct Vertex { float4 p,n,color,mat; };
struct Frame {
    float4x4 vp, mirror, camera;
    float4 env, view, fx, car, extra;
};
struct Raster {
    float4 pos [[position]];
    float4 world,normal,color,mat;
    float3 local, localEye;
};
struct Full {
    float4 pos [[position]];
    float2 uv;
};
vertex Raster geometry(uint i [[vertex_id]],device const Vertex *buffer [[buffer(0)]],
                       constant Frame &f [[buffer(1)]],constant float4x4 &model [[buffer(2)]]) {
    Vertex a=buffer[i];
    Raster o;
    float4 w=model*float4(a.p.xyz,1);
    o.pos=f.vp*w;
    o.world=float4(w.xyz,a.p.w);
    o.local=a.p.xyz;
    float3 eye=f.camera[3].xyz-model[3].xyz;
    o.localEye=float3(dot(eye,model[0].xyz),dot(eye,model[1].xyz),dot(eye,model[2].xyz));
    o.normal=float4((model*float4(a.n.xyz,0)).xyz,a.n.w);
    o.color=a.color; o.mat=a.mat;
    return o;
}
vertex Full fullscreen(uint i [[vertex_id]]) {
    float2 p=float2(i==1 ? 3.0:-1.0,i==2 ? 3.0:-1.0);
    return {float4(p,0.99999,1),p*float2(0.5,-0.5)+0.5};
}
constexpr sampler tiled(coord::normalized, address::repeat, filter::linear, mip_filter::linear);
constexpr sampler screen(coord::normalized, address::clamp_to_edge, filter::linear);

float hash21(float2 p) {
    float3 p3=fract(float3(p.x,p.y,p.x)*float3(0.1031,0.11369,0.13787));
    p3+=dot(p3,p3.yzx+19.19);
    return fract((p3.x+p3.y)*p3.z);
}
float noise2(float2 p) {
    float2 i=floor(p),a=fract(p); a=a*a*(3.0-2.0*a);
    return mix(mix(hash21(i),hash21(i+float2(1,0)),a.x),
               mix(hash21(i+float2(0,1)),hash21(i+1.0),a.x),a.y);
}
float3 haze(float day) {
    float dusk=1.0-abs(day*2.0-1.0);
    return mix(float3(0.036,0.05,0.105),float3(0.89,0.917,1.04),day)+dusk*float3(0.41,0.11,0.048);
}
float3 sunDir(float4 env) {
    return normalize(float3(cos(env.z*0.01745),0.17+env.x*0.64,-0.54));
}
float3 sky(float3 dir,float4 env) {
    float h=max(dir.y,0.0);
    float3 base=mix(haze(env.x),mix(float3(0.007,0.015,0.05),float3(0.194,0.43,0.8),env.x),smoothstep(0.0,0.67,h));
    float glow=max(dot(dir,sunDir(env)),0.0);
    base+=float3(1.0,0.79,0.57)*(0.4*pow(glow,12.0)+6.0*pow(glow,360.0))*env.x;
    return mix(base,haze(env.x)*0.78,env.y*0.51);
}
float3 horizon(float3 d,float4 env) {
    float3 col=sky(d,env);
    float az=atan2(d.x,d.z);
    float2 p=d.xz*4.0;
    for(int i=0;i<3;i++) {
        float a=float(i);
        float crest=0.135-0.049*a+noise2(p+a*5.2)*0.145+noise2(p*4.3)*0.044;
        float3 ridge=haze(env.x)*mix(0.88,0.46,a*0.46);
        col=mix(col,ridge,1.0-smoothstep(crest-0.003,crest+0.003,d.y));
    }
    if(d.y < -0.024) {
        float wave=noise2(float2(az*40.0,d.y*300.0+env.z));
        col=mix(col,float3(0.043,0.092,0.141)*(0.5+wave+env.x),smoothstep(0.024,0.18,-d.y));
    }
    return col;
}
fragment float4 atmosphere(Full o [[stage_in]],constant Frame &f [[buffer(1)]]) {
    float2 ndc=o.uv*2.0-1.0;
    float3 ray=float3(ndc.x*f.view.x*f.env.w,-ndc.y*f.env.w*(1.0-2.0*f.view.y),-1);
    float3 d=normalize((f.camera*float4(ray,0)).xyz);
    return float4(horizon(d,f.env),1);
}
// Cook-Torrance GGX, Schlick-GGX visibility and diffuse sky bounce.
float3 shade(float3 a,float3 n,float3 v,float rough,float metal,float ao,float4 env) {
    float3 l=sunDir(env),h=normalize(v+l);
    float nv=max(0.015,dot(n,v)),nl=max(0.001,dot(n,l)),nh=max(0.0,dot(n,h));
    float3 f0=mix(float3(0.04),a,metal);
    float3 fres=f0+(1.0-f0)*pow(clamp(1.0-dot(h,v),0.0,1.0),5.0);
    float alpha=rough*rough;
    float d=nh*nh*(alpha*alpha-1.0)+1.0;
    float D=alpha*alpha/max(0.00001,3.141593*d*d);
    float k=(rough+1.0)*(rough+1.0)*0.125;
    float G=0.25/((nv*(1.0-k)+k)*(nl*(1.0-k)+k));
    float3 spec=D*G*fres;
    float3 sun=mix(float3(0.43,0.52,0.92),float3(3.44,3.24,2.95),env.x)*(1.0-env.y*0.48);
    float3 direct=((1.0-fres)*a*(1.0-metal)*0.31831+spec)*sun*nl;
    float3 refl=reflect(-v,n);
    float3 ambient=mix(float3(0.14,0.104,0.116),float3(0.7,0.79,0.96),n.y*0.5+0.5);
    float3 ibl=mix(f0,float3(1.0),pow(max(1.0-nv,0.0),5.0))*sky(refl,env)*(1.0-rough*0.83);
    return direct+(a*ambient*(0.2+env.x*0.83)+ibl)*ao;
}
fragment float4 material(Raster o [[stage_in]],constant Frame &f [[buffer(1)]],
                         texture2d<float> road [[texture(0)]], texture2d<float> normals [[texture(1)]],
                         texture2d<float> arm [[texture(2)]],texture2d<float> atlas [[texture(3)]],
                         texture2d<float> mirrorMap [[texture(4)]]) {
    int id=int(o.world.w+0.5);
    bool glazing=id==22;
    if(glazing) id=3;
    float3 p=o.world.xyz, q=o.local, eye=f.camera[3].xyz;
    float3 v=normalize(eye-p);
    float dist=length(eye-p);
    if(f.view.y>0.5 && (id==1 || id==20 || id==9 || p.y<f.extra.x-0.09)) discard_fragment();
    float3 n=normalize(o.normal.xyz+float3(0,0.00001,0));
    if(dot(n,v)<0.0) n=-n;
    float3 srgb=o.color.xyz;
    float rough=o.color.w,metal=o.mat.x,emission=o.mat.y,ao=o.normal.w;
    float3 reflected=float3(0);
    float wet=0.0;
    float3 light=float3(0);
    if(id==1) {
        float2 uv=p.xz*0.29;
        float3 ar=arm.sample(tiled,uv).rgb;
        float2 grain=normals.sample(tiled,uv).xy*2.0-1.0;
        float pools=noise2(p.xz*0.36)*0.78+noise2(p.xz*1.41)*0.22;
        wet=clamp(0.045+f.env.y*0.21+smoothstep(0.54,0.66,pools+f.env.y*0.21)*0.71,0.0,0.96);
        srgb=road.sample(tiled,uv).rgb*float3(0.86,1.02,1.31)*(1.0-0.37*wet);
        ao=ar.r;
        rough=mix(max(0.54,ar.g),0.066,wet);
        n=normalize(n+float3(grain.x,0,grain.y)*mix(0.85,0.043,wet));
        float4 clip=f.mirror*float4(p,1);
        float2 st=clip.xy/max(0.01,clip.w)*float2(0.5,-0.5)+0.5;
        float2 ripple=grain*(0.023-0.019*wet)+float2(0.001*sin(p.x*45.0+f.env.z*4.0),0);
        reflected=mirrorMap.sample(screen,st+ripple).rgb;
        wet*=1.0-smoothstep(48.0,105.0,dist);
        float2 ax=float2(cos(f.car.w),sin(f.car.w));
        float2 rel=p.xz-f.car.xz;
        float2 local=float2(dot(rel,ax),dot(rel,float2(-ax.y,ax.x)));
        float shadow=1.0-smoothstep(0.68,1.0,length(local/float2(1.69,3.29)));
        ao*=1.0-0.9*shadow;
        float depth=-local.y;
        float beamRange=smoothstep(2.1,3.8,depth)*(1.0-smoothstep(8.0,28.0,depth));
        float dx=(abs(local.x)-0.635-depth*0.056)/max(0.39,depth*0.19);
        light=float3(1,0.91,0.78)*beamRange*exp(-dx*dx)*(0.025+0.25*(1.0-f.env.x));
    } else if(id==20){
        // Satin metal floor tiles, tiny seams and the reflected silhouette in the turntable.
        float2 uv=q.xz*1.04;
        float2 edge=abs(fract(uv)-0.5);
        float seam=smoothstep(0.491,0.5,max(edge.x,edge.y));
        float radial=length(q.xz);
        float glow=exp(-abs(radial-3.52)*6.5);
        float2 brushed=normals.sample(tiled,q.xz*0.126).xy-0.5;
        float4 clip=f.mirror*float4(p,1);
        float2 st=clip.xy/max(0.01,clip.w)*float2(0.5,-0.5)+0.5;
        float2 ripple=brushed*0.039;
        reflected=mirrorMap.sample(screen,st+ripple).rgb;
        ao=0.94-smoothstep(0.02,0.37,1.0-length(q.xz/float2(1.8,3.34)))*0.9;
        srgb*=0.91+brushed.x*0.32-seam*0.51;
        wet=0.48;
        light=float3(0.063,0.31,0.43)*glow;
    } else if(id==21){
        float2 window=float2(abs(n.z)>0.5?q.x:q.z,q.y)*float2(1.16,1.09);
        float u=floor(window.x);
        float height=1.1+hash21(float2(u,18.3))*4.2;
        float2 cell=window*float2(4.0,5.0);
        float2 tile=fract(cell);
        float sparkle=hash21(floor(cell));
        float lit=smoothstep(0.19,0.33,min(tile.x,tile.y))*(1.0-smoothstep(0.67,0.86,max(tile.x,tile.y)));
        float3 tint=mix(float3(0.31,0.61,1.0),float3(1.0,0.57,0.23),step(0.77,sparkle));
        if(window.y<height){
            light=tint*lit*step(0.56,sparkle)*(0.12+0.49*sparkle);
        } else {
            light=float3(0.031,0.065,0.119)*clamp(5.5-window.y,0.0,1.0);
        }
        light+=float3(0.07,0.12,0.19)*pow(max(0.0,n.y+v.y+0.67),3.0);
    } else if(id==2) {
        float bands=fract(q.z*0.46+q.y*0.725-abs(q.x)*0.11+0.18);
        float mask=min(bands,0.397-bands);
        if(q.z>-0.92 && q.z<0.92 && abs(q.x)>0.88) mask=0.324-q.y;
        if(q.z < -1.02) mask=abs(q.x)-(0.296+clamp(q.z+2.42,0.0,1.3)*0.132);
        if(mask>0.0) srgb=float3(0.018,0.414,0.231);
        if(abs(mask)<0.012) srgb=float3(0.975);
    } else if(id==3) {
        // The player's glass is sorted after the opaque cabin, with depth writes disabled.
        rough=0.12;
    } else if(id>=14 && id<=18) {
        float2 uv=o.mat.zw;
        float2 edge=abs(uv-0.5);
        float gasket=length(max(edge-float2(0.393,0.321),0.0)*float2(1.0,0.63));
        float aperture=1.0-smoothstep(0.096,0.11,gasket);
        float2 xy=float2(uv.x-0.5,uv.y-0.52);
        float2 d=float2(abs(xy.x)-0.219,xy.y);
        if(id==17) d=float2(xy.x,abs(xy.y)-0.221);
        if(id==18) d=xy;
        float radius=length(d*float2(id==17?0.68:1.0,id==15?0.45:0.81));
        if(id==14 || id==18){
            // Evaluate each recessed projector in metres, independent of lens UV stretch.
            // Closest approach of the eye ray to the bulb gives a round aperture even
            // under the very shallow Group C cover. The perimeter clips hidden bulbs.
            float3 ray=normalize(o.localEye-q);
            float3 center=id==14 ? float3(0.543,0.392,-2.067):float3(0.676,0.465,-1.92);
            float3 t=float3(abs(q.x),q.y,q.z)-center;
            ray.x*=sign(q.x);
            float3 s=t-float3(0.181,0.008,0.012);
            float3 a=t-ray*dot(ray,t);
            float3 b=s-ray*dot(ray,s);
            float3 radial=(id==14 && dot(b,b)<dot(a,a))?b:a;
            float3 axis=normalize(cross(float3(0,1,0),ray)+float3(0.00001,0,0));
            d=float2(dot(radial,axis),dot(radial,cross(ray,axis)));
            radius=length(radial)*(id==14?2.49:2.17);
        }
        float lens=1.0-smoothstep(0.149,0.168,radius);
        float rim=smoothstep(0.144,0.165,radius)*(1.0-smoothstep(0.172,0.196,radius));
        float facets=0.5+0.5*cos(atan2(d.y,d.x)*24.0+radius*8.0);
        float bulb=(0.028+0.156*facets+3.1*exp(-285.0*radius*radius))*lens;
        float drl=0.0;
        if(id==16){
            bulb*=0.17;
            drl=1.0-smoothstep(0.026,0.059,min(abs(uv.y-0.69-0.18*uv.x),abs(uv.x-0.82-0.16*uv.y)));
        }
        if(id==17) drl=1.0-smoothstep(0.034,0.067,min(abs(uv.x-0.849),abs(uv.y-0.85)));
        if(id==15) drl=0.28*(1.0-smoothstep(0.022,0.048,abs(uv.y-0.813)));
        float3 tint=id==14 ? float3(1.0,0.628,0.301):float3(0.62,0.85,1.0);
        srgb=float3(0.053,0.068,0.091)+aperture*(0.37*rim+0.28*lens*facets);
        light=tint*aperture*(bulb*1.72+drl*2.7+0.28*exp(-radius*7.0));
        light+=aperture*0.26*pow(max(0.0,1.0-abs(uv.y-0.93+uv.x*0.21)),32.0);
        light+=aperture*tint*rim*(0.09+0.34*facets);
    } else if(id==23) {
        float2 uv=o.mat.zw;
        float turbulence=noise2(uv*float2(7.0,12.0)-float2(0,f.env.z*31.0));
        float jet=(1.0-uv.y)*(0.6+turbulence);
        if(uv.y>0.58+turbulence*0.52) discard_fragment();
        light=mix(srgb*srgb,float3(0.86,0.98,1.0),smoothstep(0.26,1.09,jet))*jet*7.5;
    } else if(id==24) {
        float2 wall=q.yz;
        float grooves=sin(224.0*length(wall));
        srgb*=1.0+grooves*0.13;
        rough=0.57+0.069*grooves;
        ao=0.79;
    } else if(id==25) {
        ao=0.78;
        float turn=atan2(n.z,n.y);
        float spoke=pow(abs(cos(turn+0.47)),16.0);
        srgb*=0.86+0.19*spoke;
    } else if(id==19) {
        float2 grid=fract(o.mat.zw*float2(57,15));
        srgb*=mix(0.24,2.1,step(0.827,max(grid.x,grid.y)));
        ao=0.56;
    } else if(id==4) {
        float2 weave=floor((q.xz+q.y)*220.0);
        srgb*=mix(0.74,1.54,step(0.5,fract((weave.x+weave.y)*0.5)));
    } else if(id==5 || id==13) {
        srgb=atlas.sample(tiled,o.mat.zw).rgb;
    } else if(id==6) {
        float2 pane=float2((abs(n.x)>0.55 ? p.z:p.x)*0.36,p.y*0.286);
        float2 cell=fract(pane);
        if(cell.x<0.09 || cell.y<0.18) srgb*=0.47;
        else if(hash21(floor(pane))>0.65) { srgb=float3(1,0.798,0.59); emission=1.78*(1.0-f.env.x); }
    } else if(id==7) {
        float2 uv=p.xz*5.3+p.y*float2(3.61,4.7);
        float bud=noise2(uv*0.67)+noise2(uv*2.7)*0.47+noise2(uv*7.0)*0.22;
        float rim=1.0-clamp(dot(n,v),0.0,1.0);
        if(bud<0.589+rim*rim*0.6) discard_fragment();
        srgb*=0.28+0.66*bud;
        emission=0.14;
    } else if(id==10) {
        srgb=0.64+0.34*sin(f.env.z*1.2+p.x*0.03+float3(1,3,5));
    }
    float3 a=srgb*srgb;
    float3 color=shade(a,n,v,rough,metal,ao,f.env)+a*emission;
    if(id==20) color=mix(color,reflected,wet*0.57)*ao;
    if(id==1) {
        float fresnel=0.22+0.62*pow(clamp(1.0-dot(n,v),0.0,1.0),3.0);
        float leaves=smoothstep(0.38,0.63,noise2(p.xz*0.33)+noise2(p.xz*2.7)*0.15);
        color=mix(color,reflected,wet*fresnel)*ao*mix(1.0,0.52+0.48*leaves,f.extra.y);
    }
    if(id==2 || id==3 || id==4 || id==11 || (id>=14 && id<=18)) {
        // Directional clear coat. The two soft strips follow the reflection vector.
        float3 r=reflect(-v,n);
        float lit=0.25+0.75*f.env.x;
        float fres=0.032+0.36*pow(clamp(1.0-dot(n,v),0.0,1.0),4.0);
        float band=exp(-abs(r.y-0.245-0.122*r.x)*44.0);
        float ceiling=exp(-abs(r.z+0.267-0.134*r.y)*61.0)*smoothstep(0.15,0.67,r.y);
        float windows=smoothstep(0.4,0.54,fract(r.x*7.0+r.z*3.0));
        float energy=(band*(0.68+0.32*windows)+ceiling*0.77)*(0.28+fres);
        color*=mix(0.57,1.03,smoothstep(-0.15,0.62,r.y));
        color+=float3(0.73,0.866,1.0)*lit*(energy+fres*max(0.0,r.y)*0.24);
        if(id==2 || id==11) {
            float base=smoothstep(0.04,0.61,q.y);
            float horizonLine=exp(-abs(r.y-0.09-0.17*r.z)*8.0);
            color*=0.59+base*0.41;
            color+=(float3(0.48,0.69,0.99)+a)*lit*horizonLine*(0.058+0.14*fres);
            color+=a*0.073*lit*smoothstep(-0.2,0.3,r.y);
        }
    }
    if(id==25){
        float3 r=reflect(-v,n);
        float x=abs(r.y-0.32)+abs(r.z+0.27)*0.17;
        color*=0.69;
        color+=exp(-x*6.0)*(0.12+0.29*srgb);
    }
    if(f.extra.z>0.5){
        if(id==11 || id==2 || id==4 || id==3){
            float3 r=reflect(-v,n);
            float2 strip=abs(fract((r.xz/max(0.25,r.y))*float2(0.73,0.38))-0.5);
            float power=(1.0-smoothstep(0.014,0.043,strip.x))*(1.0-smoothstep(0.23,0.4,strip.y));
            color+=float3(0.68,0.84,1.0)*power*smoothstep(0.25,0.71,r.y)*0.68;
            float2 pane=fract(float2(atan2(r.x,r.z)*8.2,5.0*r.y));
            float windows=step(0.08,min(pane.x,pane.y))*smoothstep(-0.06,0.21,r.y)*(1.0-smoothstep(0.33,0.6,r.y));
            color+=float3(0.054,0.071,0.094)*windows;
        }
        color*=mix(1.0,0.37,smoothstep(7.0,16.0,dist));
    }
    if(id==0 && emission>0.0 && srgb.r>0.97 && srgb.g<0.25){
        color.g*=0.58;
        color.b*=0.34;
    }
    color+=light;
    float fog=1.0-exp(-max(dist-10.0,0.0)*(0.0048+0.004*f.env.y)*exp(-max(0.0,p.y-f.extra.x)*0.009));
    return float4(mix(color,haze(f.env.x),fog*(1.0-f.extra.z)),glazing?clamp(0.68+0.31*pow(1.0-clamp(dot(v,n),0.0,1.0),2.0),0.45,0.94):min(1.0,dist/256.0));
}
struct Particle { float4 pos [[position]]; float4 tint; float2 uv; };
vertex Particle spray(uint vid [[vertex_id]],uint iid [[instance_id]],constant Frame &f [[buffer(1)]]) {
    float2 corners[6]={float2(-1,-1),float2(1,-1),float2(-1,1),float2(-1,1),float2(1,-1),float2(1,1)};
    float2 uv=corners[vid];
    float i=float(iid),time=f.env.z;
    float3 seed=float3(hash21(float2(i,1)),hash21(float2(i,2)),hash21(float2(i,3)));
    float3 anchor=f.car.xyz;
    float3 p;
    float4 tint;
    float2 size;
    if(iid<700) {
        float3 drift=float3(sin(time+i)*1.75+time*0.42,-time*(0.65+seed.x),cos(time*0.72+i));
        float3 span=float3(35,12,35);
        p=anchor+span*(fract(seed+(drift-anchor)/span)-float3(0.5,0.15,0.5));
        size=float2(0.052,0.032+0.021*sin(time*4.0+i));
        tint=float4(1.42,0.57,0.76,f.extra.y*0.85);
    } else if(iid<2100) {
        float3 span=float3(24,16,24);
        p=anchor+span*(fract(seed+(float3(time*0.71,-time*22.0,0)-anchor)/span)-float3(0.5,0.3,0.5));
        size=float2(0.009,0.18);
        tint=float4(0.68,0.82,1,0.26*f.env.y);
    } else {
        float life=fract(seed.x+time*1.5);
        float2 right=float2(cos(f.car.w),sin(f.car.w));
        float2 off=right*(seed.y<0.5 ? -0.87:0.87)+float2(-right.y,right.x)*(1.5+life*6.0);
        p=anchor+float3(off.x,0.25+life*seed.z*1.69,off.y);
        size=float2(0.17+life*0.9);
        tint=float4(0.75,0.78,0.86,(1.0-life)*0.19*f.fx.z);
    }
    float3 offset=(f.camera*float4(uv*size,0,0)).xyz;
    return {f.vp*float4(p+offset,1),tint,uv};
}
fragment float4 petal(Particle p [[stage_in]]) {
    return float4(p.tint.rgb,p.tint.a*(1.0-smoothstep(0.3,1.0,dot(p.uv,p.uv))));
}
fragment float4 finish(Full o [[stage_in]],constant Frame &f [[buffer(1)]],texture2d<float> scene [[texture(0)]]) {
    float2 uv=o.uv, delta=uv-float2(0.5,0.46);
    float2 dir=delta*float2(f.view.x,1.0);
    float radius=length(dir);
    float boost=f.fx.x;
    float edge=smoothstep(0.21,0.86,radius);
    float hot=smoothstep(0.68,0.99,boost);
    float burst=f.view.z;
    float wave=exp(-abs(radius-(1.0-burst)*1.22)*29.0)*burst*hot;
    float intensity=edge*boost;
    float2 st=uv-delta*wave*0.045;
    float4 center=scene.sample(screen,st);
    float coc=f.fx.y*smoothstep(1.3,9.6,abs(center.a*256.0-f.view.w))*(1.0-0.58*f.extra.z);
    float radial=intensity*(0.010+0.009*hot+0.007*burst);
    float3 color=center.rgb;
    float3 bloom=float3(0);
    float2 texel=1.0/float2(scene.get_width(),scene.get_height());
    for(int i=0;i<8;i++){
        float a=float(i)*2.39996;
        float2 offset=float2(cos(a),sin(a))*texel*(1.2+float(i)*0.72);
        float3 b=scene.sample(screen,st+offset).rgb;
        bloom+=max(b-1.12,0.0);
        if(radial+coc>0.0001) color+=scene.sample(screen,st+offset*coc-delta*radial*float(i)).rgb;
    }
    if(radial+coc>0.0001) color/=9.0;
    color+=bloom*0.043;
    color*=1.0-0.39*dot(delta,delta);
    if(boost>0.001) {
        // Sector hash controls each ribbon's width, length and phase independently.
        float angle=atan2(dir.y,dir.x);
        float sector=(angle+3.141593)*47.74648;
        float index=floor(sector);
        float seed=fract(sin(index*79.274)*1289.13);
        float head=fract(f.env.z*(1.42+1.83*seed)-radius*(0.75+seed)+seed*4.76);
        float width=abs(fract(sector)-0.5);
        float line=1.0-smoothstep(0.015,0.047+0.132*seed,width);
        float streak=line*smoothstep(0.64,0.98,head)*step(0.46-boost*0.22,seed);
        float3 tint=mix(float3(0.047,0.56,1.0),float3(0.56,0.14,1.0),hot*0.92);
        float3 hue=mix(tint,float3(0.11,0.91,1.0),seed);
        float2 split=delta*intensity*0.008;
        color.r=mix(color.r,scene.sample(screen,st+split).r,0.28*intensity);
        color.b=mix(color.b,scene.sample(screen,st-split).b,0.28*intensity);
        color+=hue*intensity*(streak*(0.63+hot+burst)+0.108*intensity);
        color+=wave*(float3(0.42,0.43,0.63)+tint);
    }
    color+=dot(delta,delta)*f.fx.w*float3(1.5,0.02,0.01);
    color=clamp((color*(2.51*color+0.03))/(color*(2.43*color+0.59)+0.14),0.0,1.0);
    return float4(pow(color,float3(1.0/2.2)),1);
}
