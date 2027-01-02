#pragma once
#include "cat.h"
#include "perch.h"
#include <algorithm>
#include <cmath>
#include <random>
#include <type_traits>

namespace snow {
inline double Ease(double x) {
    x = std::clamp(x, 0., 1.);
    return x*x*(3-2*x);
}
inline double Density(double x, bool perch=false) { return Ease(perch ? (x+94)/40 : (x+230)/150)*Ease((200-x)/45); }
inline double Hash(int n) {
    double v = sin(n*127.1+11.7)*43758.5453;
    return v-floor(v);
}

template<int Left, int Right, int Samples>
struct Bed {
    static constexpr int count = (Right-Left)*Samples;
    static constexpr double step = 1. / Samples;
    using Values = std::array<double, count>;
    Values h{};
    bool empty = true;
    static double X(int i) { return Left+(i+.5)/Samples; }
    static int Index(double x) { return int(floor((x-Left)*Samples)); }
    double Height(double x) const {
        int i = Index(x);
        return i>=0 && i<count ? h[i] : 0;
    }
    template<class Limit>
    void Land(double x, double area, Limit limit) {
        double center = x;
        for (double p : {x-5,x+5}) if (Height(p)<Height(center)) center = p;
        int m = Index(center);
        for (int i=std::max(0,m-6*Samples); i<=std::min(count-1,m+6*Samples); ++i) {
            double d = (X(i)-center)/2.2;
            double add = std::min(area/(2.2*2.507)*exp(-d*d/2), std::max(0.,limit(X(i))-h[i]));
            h[i] += add;
            if (add>0) empty = false;
        }
        Smooth(m-14*Samples,m+14*Samples);
    }
    void Smooth(int first,int last) {
        first=std::max(1,first);
        last=std::min(count-2,last);
        if (first>last) return;
        for (int pass=0; pass<3; ++pass) {
            auto was = h;
            for (int i=first; i<=last; ++i)
                h[i] += (was[i-1]+was[i+1]-2*was[i])*.4*std::min(1.,was[i]/2);
        }
    }
    void Melt(double amount) {
        if (empty) return;
        empty = true;
        for (auto& v : h) {
            v = std::max(0.,v-amount);
            if (v>0) empty = false;
        }
    }
};
using Cheek = Bed<-28,0,2>;
using Coat = Bed<0,170,2>;
using Ledge = Bed<-230,cat::cornerX,1>;
using Profile = Coat::Values;
constexpr int N = Coat::count;

// Sample the same artwork used by the shelf window, once per design.
struct Shelf {
    static constexpr int left=-64, count=cat::cornerX-left, span=22, least=12;
    static constexpr double step=4;
    std::array<double,count> top{}, hold{};
    std::array<int,count> piece{};
    static int Index(double x) { return int(floor(x))-left; }
    double Hold(double x) const {
        int i=Index(x);
        return i>=0 && i<count ? hold[i] : 0;
    }
    using Run=std::pair<int,int>;
    using Line=std::array<double,count>;
    static std::vector<Run> Runs(const Line& y) {
        std::vector<Run> runs;
        for (int i=0;i<count;) {
            int a=i++;
            if (y[a]<0) continue;
            while (i<count && y[i]>=0 && (y[i]==0)==(y[a]==0) && abs(y[i]-y[i-1])<=step) ++i;
            runs.emplace_back(a,i);
        }
        return runs;
    }
    static bool Bridge(Line& y) {
        const auto runs=Runs(y);
        for (auto [a,b]:runs) for (auto [c,d]:runs) {
            if (c<=b || c-b>span || !y[a] || !y[c] || std::max(b-a,d-c)<least) continue;
            int l=b-1,r=c;
            auto cost=[&](int i,int j){ return abs(y[i]-y[j])+.5*(j-i); };
            for (int i=b-1;i>=std::max(a,b-4);--i)
                for (int j=c;j<std::min(d,c+4);++j)
                    if (cost(i,j)<cost(l,r)) { l=i; r=j; }
            double high=*std::min_element(y.begin()+l+1,y.begin()+r);
            if (high<0 || high>=std::min(y[l],y[r])-10 || abs(y[l]-y[r])>step) continue;
            for (int i=l+1;i<r;++i) y[i]=y[l]+(y[r]-y[l])*(i-l)/(r-l);
            return true;
        }
        return false;
    }
    explicit Shelf(const cat::PerchSpec& art) {
        constexpr int w=count*4,h=(110-20)*4;
        std::vector<BYTE> pixels(w*h*4);
        Gdiplus::Bitmap bmp(w,h,w*4,PixelFormat32bppPARGB,pixels.data());
        Gdiplus::Graphics g(&bmp);
        g.ScaleTransform(4,4);
        g.TranslateTransform(-left,-20);
        perch::Draw(g,art);
        g.Flush(Gdiplus::FlushIntentionSync);
        Line y;
        y.fill(-1);
        piece.fill(-1);
        for (int i=0;i<count;++i) for (int row=0;row<h;++row)
            if (pixels[(row*w+i*4+2)*4+3]>127) {
                y[i]=row ? 20+row*.25 : 0;
                break;
            }
        // A wide wall has a board in front. Narrow cords interrupt a continuous surface.
        for (auto [a,b]:Runs(y)) if (!y[a] && b-a>span)
            std::fill(y.begin()+a,y.begin()+b,cat::cornerY);
        while (Bridge(y)) {}
        for (auto [a,b]:Runs(y)) {
            if (!y[a]) continue;
            int flat=0;
            Line grip{};
            for (int i=a;i<b;++i) {
                int l=std::max(a,i-3),r=std::min(b-1,i+3);
                grip[i]=1-Ease(abs(y[r]-y[l])/std::max(1,r-l)-.55);
                if (grip[i]>.5) ++flat;
            }
            if (flat<least) continue;
            double before=a && y[a-1]>=0 && y[a-1]<y[a] ? 4 : 8;
            double after=b<count && y[b]>=0 && y[b]<y[b-1] ? 4 : 8;
            for (int i=a;i<b;++i) {
                int l=std::max(a,i-2),r=std::min(b-1,i+2);
                for (int j=l;j<=r;++j) top[i]+=y[j]/(r-l+1);
                piece[i]=a;
                hold[i]=grip[i]*Ease((i-a)/before)*Ease((b-1-i)/after);
            }
        }
    }
};

struct Move {
    double x=0,y=0,c=1,s=0;
    struct XY { double x,y; };
    XY At(double a,double b) const { return {x+c*a-s*b,y+s*a+c*b}; }
    static Move CheekFrame(const cat::HeadTransform& head,double slip=0) {
        double angle=(head.angle-45)*.0174532925199433;
        // Slide down and out along the cheek before the snow breaks free.
        return {head.center.X-3*slip,head.center.Y+6*slip,cos(angle),sin(angle)};
    }
};

struct Pile {
    static constexpr int tuck=24;
    Profile body{};
    Cheek::Values uprightCheek{}, cheekHold{};
    static double CheekSlip(const cat::Pose& pose) {
        double t=std::clamp((1.-pose.alert)*2,0.,1.);
        return t*t;
    }
    static double CheekVisibility(const cat::Pose& pose) { return Ease((pose.alert-.5)/.23); }

    struct Lead {
        double x=0,y=0;
        Cheek::Values cheek{};
        Profile crown{};
    };
    double SurfaceY(int i,Gdiplus::PointF gaze,bool cheek) const {
        const auto& a=gaze.X<0 ? left : right;
        const auto& b=gaze.Y<0 ? up : down;
        if (cheek) return uprightCheek[i]+abs(gaze.X)*a.cheek[i]+abs(gaze.Y)*b.cheek[i];
        return base[i]+abs(gaze.X)*a.crown[i]+abs(gaze.Y)*b.crown[i];
    }
    Lead left,right,up,down;
    cat::HeadTransform SnowHead(const cat::Pose& pose,bool longhair,float headroom) const {
        auto transform=cat::StockHead(pose,longhair,headroom);
        const auto gaze=transform.gaze;
        const auto& a=gaze.X<0 ? left : right;
        const auto& b=gaze.Y<0 ? up : down;
        transform.center.X+=float(abs(gaze.X)*a.x+abs(gaze.Y)*b.x);
        transform.center.Y+=float(abs(gaze.X)*a.y+abs(gaze.Y)*b.y);
        return transform;
    }

    static constexpr double cheekDepth=2.25;
    double CheekHeight(int i,const Cheek& bed) const {
        return cheekHold[i]*bed.h[i];
    }
    std::array<int,N> edge{};
    Move Carried(const cat::HeadTransform& now) const {
        double angle=(now.angle-rest.angle)*.0174532925199433;
        double c=cos(angle),s=sin(angle);
        return {now.center.X-c*rest.center.X+s*rest.center.Y,
                now.center.Y-s*rest.center.X-c*rest.center.Y,c,s};
    }

    Profile base{}, hold{}, release{}, texture{}, contact{};
    // What is worn goes on past the coat's right end.
    bool overruns=false;
    std::array<Profile,2> ear{};
    std::array<bool,N> head{};
    std::array<int,N> part{};
    static constexpr double sheer = 9;
    cat::HeadTransform rest;
    static constexpr double none = 1000;

    template<class Radius>
    Profile Blur(const Profile& values, Radius radius, bool all=false) const {
        Profile result{};
        for (int i=0;i<N;++i) {
            if (!all && base[i]==none) continue;
            double r = radius(i), sum = 0, weight = 0;
            int k = int(6*r);
            for (int j=std::max(0,i-k);j<=std::min(N-1,i+k);++j) {
                if (!all && (base[j]==none || part[j]!=part[i])) continue;
                double d = (j-i)*.5/r, w = exp(-d*d/2);
                sum += values[j]*w;
                weight += w;
            }
            result[i] = sum/weight;
        }
        return result;
    }

    explicit Pile(const cat::SkinSpec& skin) {
        cat::Pose pose{};
        pose.tailDirection = 1;
        rest = cat::StockHead(pose,skin.longhair);
        // Follow the exposed curve outside the window corner, below the ledge.
        constexpr int w = N*2, rows = (cat::cornerY+40+22)*4;
        std::vector<BYTE> pixels(w*rows*4);
        Gdiplus::Bitmap bmp(w,rows,w*4,PixelFormat32bppPARGB,pixels.data());
        Gdiplus::Graphics g(&bmp);
        g.ScaleTransform(4,4);
        g.TranslateTransform(0,40);
        auto read = [&] {
            g.Flush(Gdiplus::FlushIntentionSync);
            Profile edge;
            edge.fill(none);
            for (int i=0;i<N;++i) {
                auto alpha = [&](int y) { return pixels[(w*y+2*i+1)*4+3]/255.; };
                for (int y=1;y<rows;++y) if (alpha(y)>.5) {
                    edge[i] = -40+(y+1-alpha(y)-alpha(y-1))/4;
                    break;
                }
            }
            return edge;
        };
        Profile face{};
        cat::Draw(g,pose,skin,cat::topPadding,
            [&](auto&) { body=read(); g.Clear(Gdiplus::Color(0,0,0,0)); },
            [&](auto&) { face=read(); });
        for (int i=0;i<N;++i) {
            base[i] = std::min(body[i],face[i]);
            if (base[i]>=cat::cornerY-2 && Coat::X(i)<=cat::cornerX) base[i]=none;
            head[i] = face[i]<=body[i];
            // Keep both surface blurs on the same stretch of outline. A hat's
            // bobble must not pull snow up from the back across a sheer drop.
            if (i>0) {
                const bool split = base[i]!=none && base[i-1]!=none && abs(base[i]-base[i-1])>sheer;
                part[i] = part[i-1] + (split ? 1 : 0);
            }
        }
        // Sample the exposed cheek in an upright head frame tilted by 45 degrees.
        cat::Pose upright{};
        upright.alert=1;
        upright.cursor={56,53};
        auto sampleHead=[&](const cat::Pose& sample,Gdiplus::PointF center,float angle) {
            auto headPose=cat::StockHead(sample,skin.longhair);
            const auto state=g.Save();
            g.TranslateTransform(center.X,center.Y);
            g.RotateTransform(angle-headPose.angle);
            g.TranslateTransform(-headPose.center.X,-headPose.center.Y);
            cat::Draw(g,sample,skin,cat::topPadding,
                [&](auto&) { g.Clear(Gdiplus::Color(0,0,0,0)); },
                [&](auto&) { face=read(); });
            g.Restore(state);
            return face;
        };
        const auto cheek=sampleHead(upright,{50,50},45);
        for (int i=0;i<Cheek::count;++i)
            uprightCheek[i]=cheek[Coat::Index(50+Cheek::X(i))]-50;
        for (int i=0;i<Cheek::count;++i) {
            double localY=(uprightCheek[i]-Cheek::X(i))*sqrt(.5);
            cheekHold[i]=Ease((-localY-5)/8)*Ease((localY+19)/4);
        }
        edge.fill(-1);
        for (int i=0;i<N;++i) if (head[i]) {
            for (int d=1;d<=tuck && edge[i]<0;++d)
                for (int j:{i-d,i+d}) if (j>=0 && j<N && !head[j] && base[j]!=none) {
                    edge[i]=j;
                    break;
                }
        }
        // Compare the actual silhouettes, so a hat covering an ear stays still.
        for (int side : {-1,1}) {
            pose.earTwitch=float(side);
            g.Clear(Gdiplus::Color(0,0,0,0));
            cat::Draw(g,pose,skin,cat::topPadding);
            const auto flick=read();
            auto& weight=ear[side>0];
            for (int i=0;i<N;++i) {
                if (!head[i] || base[i]==none || abs(flick[i]-base[i])<.7) continue;
                for (int j=std::max(0,i-12);j<=std::min(N-1,i+12);++j) {
                    if (head[j] && base[j]!=none)
                        weight[j]=std::max(weight[j],Ease(1-abs(j-i)/13.));
                }
            }
        }
        int first=N, last=-1;
        for (int i=0;i<N;++i) {
            double a=base[std::max(0,i-6)], b=base[std::min(N-1,i+6)];
            if (base[i]!=none && a!=none && b!=none) {
                const double slope=abs(b-a)/6;
                hold[i]=1-Ease((slope-.55)/(Coat::X(i)>130 ? 1.75 : 1.));
            }
            if (hold[i]>0) first=std::min(first,i);
            if (hold[i]>.5) last=i;
            int nearSeam=1;
            while (nearSeam<24 && head[std::max(0,i-nearSeam)]==head[i] &&
                   head[std::min(N-1,i+nearSeam)]==head[i]) ++nearSeam;
            double u=Ease(i%16/16.);
            double own=.16+.62*(Hash(i/16+3)*(1-u)+Hash(i/16+4)*u);
            release[i]=.02+(own-.02)*Ease(nearSeam/24.);

            // Stable broad drifts, smaller tufts and a fine edge. No frame-to-frame shimmer.
            auto noise=[i](double span,int seed) {
                double t=Coat::X(i)/span;
                int n=int(t);
                double f=Ease(t-n);
                return (1-f)*Hash(seed+n)+f*Hash(seed+n+1)-.5;
            };
            texture[i]=3.4*noise(8.7,100)+2.4*noise(3.3,200)+1.2*noise(1.45,400);

            // The lower edge catches on separate tufts. Keep the snow touching the fur,
            // with a few deeper pockets independent of the upper silhouette.
            double tuft=Ease(.46+noise(6.3,610)+.48*noise(2.7,720));
            contact[i]=std::clamp(.5+2.85*tuft+.95*noise(1.8,880),.15,3.8);
        }
        overruns=last+11>=N;
        for (int i=0;i<N;++i) hold[i]*=Ease((i-first)/20.)*Ease((last+11-i)/28.);
        hold=Blur(hold,[](int){return 4.;},true);

        // A projected hood can move farther than the skull. Register the four
        // extreme views once per skin after removing the rigid head motion.
        if (std::any_of(skin.accessories.begin(),skin.accessories.end(),
                        [](const auto& a){return a.mark.part==cat::Part::Head;})) {
            const auto center=cat::StockHead(upright,skin.longhair).center;
            const auto neutral=sampleHead(upright,center,0);
            auto measure=[&](float dx,float dy) {
                auto sample=upright;
                sample.cursor.X+=dx;
                sample.cursor.Y+=dy;
                auto gaze=cat::StockHead(sample,skin.longhair).gaze;
                double full=std::max(abs(gaze.X),abs(gaze.Y));
                auto lead=Fit(neutral,sampleHead(sample,center,0),full);
                // A turned hood also narrows. Probe the same raster along the
                // normals of the two snow layers for the remaining local offset.
                auto offset=[&](const Move& frame,double x,double y) {
                    for (int k=-16;k<=16;++k) {
                        auto p=frame.At(x,y+k*.25);
                        int u=int((p.x+full*lead.x)*4),v=int((p.y+full*lead.y+40)*4);
                        if (u<0 || u>=w || v<0 || v>=rows) return 0.;
                        if (pixels[(w*v+u)*4+3]>127)
                            return k==-16 ? 0. : (k*.25-.125)/full;
                    }
                    return 0.;
                };
                auto anchor=cat::StockHead(upright,skin.longhair);
                auto mainFrame=Carried(anchor),sideFrame=Move::CheekFrame(anchor);
                for (int i=0;i<N;++i) if (head[i] && base[i]!=none && !Tucked(i))
                    lead.crown[i]=offset(mainFrame,Coat::X(i),base[i]);
                for (int i=0;i<Cheek::count;++i) if (cheekHold[i]>0)
                    lead.cheek[i]=offset(sideFrame,Cheek::X(i),uprightCheek[i]);
                // Smooth out quarter-pixel steps from the raster probes.
                auto smooth=[](auto& values) {
                    auto raw=values;
                    for (size_t i=2;i+2<raw.size();++i)
                        values[i]=(raw[i-2]+4*raw[i-1]+6*raw[i]+4*raw[i+1]+raw[i+2])/16;
                };
                smooth(lead.crown);
                smooth(lead.cheek);
                return lead;
            };
            left=measure(-300,0);
            right=measure(300,0);
            up=measure(0,-300);
            down=measure(0,300);
        }
    }

    Lead Fit(const Profile& neutral,const Profile& turned,double full) const {
        Lead best;
        double error=none;
        // Prefer small shifts. A median vertical offset limits the influence
        // of isolated accessories and contours that appear only in one view.
        for (int n=0;n<=24;++n) {
            int shift=n%2 ? -(n+1)/2 : n/2;
            Profile offsets{};
            int count=0;
            for (int i=std::max(0,-shift);i<std::min(N,N-shift);++i)
                if (hold[i]>.2 && neutral[i]!=none && turned[i+shift]!=none)
                    offsets[count++]=turned[i+shift]-neutral[i];
            if (!count) continue;
            std::nth_element(offsets.begin(),offsets.begin()+count/2,offsets.begin()+count);
            double dy=offsets[count/2], score=0;
            for (int i=0;i<count;++i) score+=std::min(4.,abs(offsets[i]-dy));
            score/=count;
            if (score<error*.95) {
                best.x=shift*Coat::step/full;
                best.y=dy/full;
                error=score;
            }
        }
        return best;
    }

    bool Tucked(int i) const { return edge[i]>=0 && body[i]!=none; }

    // Continue the drift behind the ear, tapering off in the innermost
    // part of the overlap. Only the head masks it as the cat moves.
    double BackHeight(int i,const Profile& heights) const {
        if (!Tucked(i)) return heights[i];
        double distance=abs(edge[i]-i)/double(tuck);
        return heights[edge[i]]*(1-Ease((distance-.6)/.4));
    }

    Profile Heights(const Coat& coat) const {
        Profile raised{},raw{},h{};
        if (coat.empty) return h;
        for (int i=0;i<N;++i) raised[i]=base[i]-coat.h[i]*hold[i];
        auto surface=Blur(raised,[&](int i){return 1+coat.h[i]*.55;});
        for (int i=0;i<N;++i) {
            raw[i]=std::max(0.,base[i]-surface[i])*std::min(1.,hold[i]*4*std::min(1.,coat.h[i]/2));
            raised[i]=base[i]-raw[i];
        }
        auto smooth=Blur(raised,[](int){return 1.2;});
        for (int i=0;i<N;++i) if (base[i]!=none) {
            h[i]=std::max(0.,base[i]-smooth[i])*std::min(1.,raw[i]*2);
            h[i]+=texture[i]*std::min(1.,h[i]/4);
        }
        auto settle=[&](int i,int j) {
            if (base[i]!=none && base[j]!=none)
                h[i]=std::min(h[i],std::max(0.,base[i]-base[j]+h[j]+1));
        };
        for (int i=1;i<N;++i) settle(i,i-1);
        for (int i=N-2;i>=0;--i) settle(i,i+1);
        if (overruns) for (int i=N-28;i<N;++i) h[i]*=Ease((N-1-i)/28.);
        return h;
    }
};

struct Shed {
    bool shake, lying;
    double age=0;
    double Duration() const { return shake ? 2 : .9; }
    void Apply(cat::Pose& p) const {
        if (!shake) return;
        auto swell=[](double t,double a,double b,double c,double d) {
            return Ease((t-a)/(b-a))-Ease((t-c)/(d-c));
        };
        constexpr double pi=3.141592653589793, rate=2*pi*9.4;
        p.dreamCount=0;
        p.alert=std::max(p.alert,float(.7*swell(age,0,.3,1.25,1.85)));
        p.eyeOpen*=lying ? 0.f : float(1-swell(age,0,.06,1.1,1.25));
        if (age>1.42 && age<1.58) p.eyeOpen*=float(1-sin(pi*(age-1.42)/.16));
        double t=age-.05, f=age-.1;
        p.grooveTilt+=float(3.5*swell(t,0,.16,.76,1.1)*sin(rate*t));
        p.earTwitch+=float(.8*swell(f,0,.1,.8,1)*sin(rate*f-pi/2));
        if (age>1.62 && age<1.98) p.earTwitch-=float(sin(pi*(age-1.62)/.36));
    }
};

// Immutable snapshots let the dream cache and the departing cat retain their own snow.
struct Scene {
    std::shared_ptr<const Shelf> shelf;
    std::shared_ptr<const Pile> pile;
    Profile heights{};
    Cheek cheek;
    Ledge ledge;
    std::optional<Shed> shed;
    bool coated=false;
};
using Snapshot=std::shared_ptr<const Scene>;

enum class Ground { Cat, Edge, Air };
struct Flake {
    double x, top, speed, radius, phase, sway, life, born;
    Ground ground;
    // Detached crumbs are ballistic and never deposit again.
    double vx=0;
    double X(double age) const { return x+sway*sin(phase+age*1.3)+vx*age; }
    double Y(double age) const { return top+speed*age+(vx!=0 ? 210*age*age : 0); }
};

struct Stroke {
    double x,y,dx,dy,length;
    struct Position { double x,y; };
    Stroke(Position from,Position to)
        : x(from.x), y(from.y), dx(to.x-x), dy(to.y-y), length(std::hypot(dx,dy)) {}

    static constexpr double reach=7;
    double Taken(double column,double top,double bottom,double dt) const {
        if (length<=.2 || bottom<=top) return 0;
        const int steps=int(std::ceil(length));
        int touches=0;
        double lowest=top;
        for (int i=0;i<=steps;++i) {
            const double t=double(i)/steps;
            const double offset=x+dx*t-column;
            if (std::abs(offset)>=reach) continue;
            const double half=std::sqrt(reach*reach-offset*offset);
            const double cy=y+dy*t;
            if (cy-half<bottom && cy+half>top) {
                ++touches;
                lowest=std::max(lowest,std::min(bottom,cy+half));
            }
        }
        const double contact=dt*touches/(steps+1);
        return (lowest-top)/(bottom-top)*(1-std::exp(-contact/.02));
    }
};

struct Grain {
    double x,y,vx,vy,r,born;
    bool sliding=false;
    double Opacity(double t) const { return sliding ? 1-Ease((t-.19)/.32) : 1; }
    double X(double t) const { return x+vx*t*(1-.25*std::min(t,1.)); }
    double Y(double t) const { return y+vy*t+(sliding ? 115 : 210)*t*t; }
};

struct Opening {
    bool taken=false, holding=false;
    void Update(bool occupied,bool ready) {
        holding=occupied && !ready && (holding || !taken);
        taken=occupied;
    }
};

struct Weather {
    Coat coat, departing;
    Cheek cheek, departingCheek;
    Ledge ledge;
    std::optional<Shed> shed;
    std::shared_ptr<const cat::SkinSpec> skin;
    std::shared_ptr<const Pile> pile;
    Snapshot shown;
    std::vector<Flake> air;
    std::vector<Grain> grains;
    std::minstd_rand brushRandom{std::random_device{}()};
    double sweptArea=0;
    std::mt19937 random{std::random_device{}()};
    double due=0, fallingFor=0, sinceShown=0, last=-1;
    bool falling=false, settles=false, dirty=false;

    static constexpr double light=3, deep=6, slow=1./3, settling=20, sink=4;
    static constexpr double flakes=18, ramp=12, full=10, fillSeconds=48, ledgeSeconds=40;
    bool always=false, up=false, waiting=false;
    double lyingFor=0, pace=1, previousRoom=-1;
    Move move, cheekMove;
    double cheekVisibility=0;
    Gdiplus::PointF gaze{};
    Perch art;
    std::shared_ptr<const Shelf> shelf;
    bool Burdens() const { return shed || (always ? Depth()>=deep : !Ready()); }
    double Hold(double x,double room) const {
        return shelf ? shelf->Hold(x) : Ease((x+room)/8)*Ease((cat::cornerX-x)/8);
    }
    double Limit(double x,double room) const {
        return 6*Density(x)*(1+.13*sin(x*.085+.6)+.07*sin(x*.21+2))*Hold(x,room);
    }
    void MoveLedge(double room) {
        ledge.empty=true;
        for (int i=0;i<Ledge::count;++i) {
            double x=Ledge::X(i);
            if (Hold(x,room)<1) ledge.h[i]=std::min(ledge.h[i],Limit(x,room));
            if (ledge.h[i]>0) ledge.empty=false;
        }
    }
    struct Hit { double y,column; bool cheek=false; };
    Hit Place(double x) const {
        int i=Coat::Index(x);
        Hit best{Pile::none,x};
        if (!pile) return best;
        const bool snowy=shown && !shown->shed;
        auto top=[&](int j) {
            double y=pile->head[j] ? pile->SurfaceY(j,gaze,false) : pile->base[j];
            return y-(snowy && !pile->Tucked(j) ? shown->heights[j] : 0);
        };
        if (i>=0 && i<N && pile->base[i]!=Pile::none) {
            best.y=pile->head[i] ? pile->body[i] : top(i);
            if (snowy && pile->Tucked(i)) best.y-=pile->BackHeight(i,shown->heights);
        }
        for (int j=0;j<N;++j) if (pile->head[j] && pile->base[j]!=Pile::none) {
            auto p=move.At(Coat::X(j),top(j));
            if (abs(p.x-x)<=Coat::step && p.y<best.y) best={p.y,Coat::X(j)};
        }
        for (int j=0;j<Cheek::count;++j) if (cheekVisibility>0 && pile->cheekHold[j]>0) {
            double h=snowy ? pile->CheekHeight(j,shown->cheek) : 0;
            auto p=cheekMove.At(Cheek::X(j),pile->SurfaceY(j,gaze,true)-h*cheekVisibility);
            if (abs(p.x-x)<=Cheek::step && p.y<best.y) best={p.y,Cheek::X(j),true};
        }
        return best;
    }

    int twitchSide=0;
    bool Ready() const { return coat.empty && cheek.empty && !shed; }
    double Depth() const {
        double sum=0;
        for (int i=60;i<280;++i) sum+=coat.h[i];
        return sum/220;
    }
    void Leave() {
        air.clear();
        grains.clear();
        sweptArea=0;
        ledge={};
        due=0;
        if (shown && !shown->ledge.empty) {
            auto next=std::make_shared<Scene>(*shown);
            next->ledge={};
            shown=next->coated ? next : nullptr;
        }
    }
    void Stop() {
        if (last<0) return;
        shown.reset();
        Leave();
        coat={};
        cheek={};
        departing={};
        departingCheek={};
        shed.reset();
        twitchSide=0;
        falling=settles=dirty=false;
        fallingFor=sinceShown=0;
        last=-1;
        waiting=false;
        cheekVisibility=0;
        lyingFor=0;
    }
    void Land(const Flake& f,double room) {
        double x=f.X(f.life);
        double share=pace*332.5*f.radius*f.radius/(flakes*2.16);
        if (f.ground==Ground::Cat && settles) {
            auto hit=Place(x);
            if (pile && hit.y==Pile::none) return;
            double area=share*full/(fillSeconds*.75);
            if (hit.cheek)
                cheek.Land(hit.column,area,[](double){return Pile::cheekDepth;});
            else coat.Land(hit.column,area,[this](double){return up ? light : full;});
            dirty=true;
        } else if (f.ground==Ground::Edge && Hold(x,room)>0) {
            ledge.Land(x,share*6/ledgeSeconds,[&](double p) { return Limit(p,room); });
            dirty=true;
        }
    }
    bool Flick(int side,double now) {
        const auto& ear=pile->ear[side>0];
        double lost=0;
        std::vector<int> origins;
        for (int i=0;i<N;++i) {
            if (ear[i]<=0 || shown->heights[i]<.35) continue;
            const double amount=std::min(3.,coat.h[i]*.5)*ear[i];
            coat.h[i]-=amount;
            lost+=amount*.5;
            if (ear[i]>.28) origins.push_back(i);
        }
        if (lost<=0) return false;
        auto pick=[&]{return std::generate_canonical<double,53>(random);};
        const int count=std::clamp(int(lost/6),1,5);
        for (int k=0;k<count && !origins.empty();++k) {
            int i=origins[size_t((k+pick())*origins.size()/count)];
            double y=pile->SurfaceY(i,gaze,false)-shown->heights[i]*(.55+.45*pick());
            double radius=.9+std::min(1.1,lost/20)*pick();
            auto p=move.At(Coat::X(i),y);
            air.push_back({p.x,p.y,-25-45*pick(),radius,0,0,.42+.22*pick(),now,
                           Ground::Air,side*(24+55*pick())});
        }
        return true;
    }
    void Scatter(const Stroke& stroke,double dt,double now,double x,double y,double area) {
        sweptArea+=area;
        auto pick=[&]{return std::generate_canonical<double,32>(brushRandom);};
        while (sweptArea>=5) {
            sweptArea-=5;
            if (grains.size()>=60) continue;
            double vx=std::clamp(stroke.dx*.25/dt,-110.,110.)+50*(pick()-.5);
            double vy=-30-60*pick()+std::clamp(stroke.dy*.25/dt,-110.,0.);
            grains.push_back({x,y,vx,vy,.8+1.5*pick()*pick(),now});
        }
    }

    template<class Surface>
    bool Sweep(Surface& bed,const Stroke& stroke,double now,double room,double dt) {
        if (bed.empty || stroke.length<=.2 || dt<=0) return false;
        const Move& transform=std::is_same_v<Surface,Cheek> ? cheekMove : move;
        auto local=[&](double x,double y) -> Stroke::Position {
            return {transform.c*(x-transform.x)+transform.s*(y-transform.y),
                    transform.c*(y-transform.y)-transform.s*(x-transform.x)};
        };
        const Stroke carried(local(stroke.x,stroke.y),local(stroke.x+stroke.dx,stroke.y+stroke.dy));
        int first=Surface::Index(std::min(stroke.x,stroke.x+stroke.dx)-Stroke::reach);
        int lastColumn=Surface::Index(std::max(stroke.x,stroke.x+stroke.dx)+Stroke::reach);
        if constexpr (std::is_same_v<Surface,Coat>) {
            first=std::min(first,Coat::Index(std::min(carried.x,carried.x+carried.dx)-Stroke::reach));
            lastColumn=std::max(lastColumn,Coat::Index(std::max(carried.x,carried.x+carried.dx)+Stroke::reach));
        }
        if constexpr (std::is_same_v<Surface,Cheek>) {
            first=0;
            lastColumn=Cheek::count-1;
        }
        bool changed=false;
        for (int i=std::max(0,first);i<=std::min(Surface::count-1,lastColumn);++i) {
            double& depth=bed.h[i];
            if (depth<=0) continue;
            const double x=bed.X(i);
            bool head=false;
            double bottom=cat::cornerY, height=depth;
            if constexpr (std::is_same_v<Surface,Coat>) {
                bool tucked=pile->Tucked(i);
                bottom=tucked ? pile->body[i] : pile->base[i];
                height=pile->BackHeight(i,shown->heights);
                head=pile->head[i] && !tucked;
                if (head) bottom=pile->SurfaceY(i,gaze,false);
            } else if constexpr (std::is_same_v<Surface,Cheek>) {
                bottom=pile->SurfaceY(i,gaze,true);
                height=cheekVisibility*pile->CheekHeight(i,shown->cheek);
                head=true;
            } else if (shelf) {
                if (!shelf->Hold(x)) continue;
                bottom=shelf->top[Shelf::Index(x)];
            } else if (x < -room) continue;
            const double taken=(head ? carried : stroke).Taken(x,bottom-height,bottom,dt);
            if (taken<=0) continue;
            const double before=depth;
            depth*=1-taken;
            if (depth<.05) depth=0;
            auto p=head ? transform.At(x,bottom-height) : Move::XY{x,bottom-height};
            Scatter(stroke,dt,now,p.x,p.y,(before-depth)*Surface::step);
            changed=true;
        }
        if (!changed) return false;
        // Include the full brush footprint, even for a glancing pass.
        constexpr int margin=int(5/Surface::step);
        bed.Smooth(first-margin,lastColumn+margin);
        bed.empty=std::none_of(bed.h.begin(),bed.h.end(),[](double v){return v>0;});
        return true;
    }

    bool Brush(const Stroke& stroke,double now,double room,double dt) {
        if (!shown || shown->pile!=pile) return false;
        bool changed=Sweep(ledge,stroke,now,room,dt);
        if (settles && shown->coated && !shown->shed) {
            changed|=Sweep(coat,stroke,now,room,dt);
            changed|=Sweep(cheek,stroke,now,room,dt);
        }
        return changed;
    }
    void Spawn(double now,double room,double top,bool perch=false) {
        auto pick=[&]{return std::generate_canonical<double,53>(random);};
        double x;
        do { x=perch ? -94+294*pick() : -230+430*pick(); } while (pick()>Density(x,perch));
        double u=pick(), r=.9+1.5*u*u, speed=17+17*pick();
        auto hit=Place(x);
        double y=cat::cornerY;
        Ground ground=Ground::Air;
        if (hit.y!=Pile::none) {
            if (up || pick()>=.25) {
                ground=Ground::Cat;
                y=hit.y;
            }
        } else if (!Hold(x,room)) y+=48;
        else {
            ground=Ground::Edge;
            if (shelf) y=shelf->top[Shelf::Index(x)];
            y-=ledge.Height(x);
        }
        air.push_back({x,top,speed,r,pick()*6.2831853,2+4*pick(),std::max(10.,y-r-top)/speed,now,ground});
    }
    // Transfer the visible snow into falling crumbs, starting at its lower end.
    // Each patch crosses its release point once as the head goes down.
    void SlideCheek(double now,double previous) {
        if (!shown || shown->pile!=pile || shown->cheek.empty || shown->shed) return;
        constexpr int patch=7;
        for (int start=0;start<Cheek::count;start+=patch) {
            double area=0,x=0,y=0;
            for (int i=start;i<std::min(start+patch,Cheek::count);++i) {
                double h=pile->CheekHeight(i,shown->cheek);
                area+=h;
                x+=Cheek::X(i)*h;
                y+=(pile->SurfaceY(i,gaze,true)-h*.4)*h;
            }
            if (area<1 || grains.size()>=60) continue;
            double u=double(start)/Cheek::count;
            double release=std::clamp(1.15-1.5*u,.1,.92);
            if (previous<=release || cheekVisibility>release) continue;
            auto p=cheekMove.At(x/area,y/area);
            double r=std::clamp(sqrt(area*Cheek::step/3.14),.65,1.65);
            double vx=-18+16*(Hash(start+19)-.5);
            double vy=38-24*u+12*(Hash(start+31)-.5);
            grains.push_back({p.x,p.y,vx,vy,r,now,true});
        }
    }

    void Advance(double now,bool asleep,cat::Pose& pose,const Opening& opening,
                 const std::shared_ptr<const cat::SkinSpec>& current,double room,double top,
                 std::optional<Stroke> stroke=std::nullopt,
                 bool continuous=false,float headroom=cat::topPadding,Perch design={},bool moved=false) {
        if (waiting && last>=0) {
            for (auto& f:air) f.born+=now-last;
            for (auto& g:grains) g.born+=now-last;
            last=now;
        }
        waiting=false;
        always=continuous;
        double elapsed=last<0 ? 0 : std::max(0.,now-last), dt=std::min(.1,elapsed);
        last=now;
        up=pose.alert>.02f;
        lyingFor=up ? 0 : lyingFor+dt;
        pace=always ? slow+(1-slow)*std::min(1.,lyingFor/settling) : 1;
        falling=always || asleep || (falling && opening.taken);
        fallingFor=falling ? fallingFor+dt : 0;
        bool refresh=false;
        if (moved && !always) Leave();
        if (art!=design || moved || previousRoom!=room) {
            if (art!=design) {
                art=design;
                shelf=art ? std::make_shared<Shelf>(*art) : nullptr;
            }
            if (always || art) MoveLedge(room);
            previousRoom=room;
            refresh=true;
        }
        if (skin!=current && (falling || shown || !Ready())) {
            skin=current;
            pile=std::make_shared<Pile>(*skin);
            refresh=true;
        }
        if (pile) {
            auto head=pile->SnowHead(pose,current->longhair,headroom);
            gaze=head.gaze;
            move=pile->Carried(head);
            cheekMove=Move::CheekFrame(head,Pile::CheekSlip(pose));
            double previous=cheekVisibility;
            cheekVisibility=Pile::CheekVisibility(pose);
            if (previous>cheekVisibility && !moved && !opening.taken && !shed && pose.hunt<=.02f)
                SlideCheek(now,previous);
        }
        if (!up && !cheek.empty) {
            cheek.Melt(dt*sink);
            // Publish the empty bed immediately, even if the cat wakes before
            // the next regular quarter-second snapshot.
            refresh|=cheek.empty;
            dirty=true;
        }
        if (shed) {
            shed->age+=dt;
            if (pose.alert>.02f) shed->lying=false;
            if (shed->age>=shed->Duration()) {
                shed.reset();
                departing={};
                departingCheek={};
                refresh=true;
            }
        } else if ((opening.holding || (up && (!always || pose.hunt>.02f || Depth()>=deep))) && !Ready()) {
            shed=Shed{Depth()>=(always ? deep : 2),pose.alert<=.02f};
            departing=coat;
            departingCheek=cheek;
            coat={};
            cheek={};
            refresh=true;
        } else if (up && !coat.empty) {
            for (double& v:coat.h) if (v>light) {
                v=std::max(light,v-dt*sink);
                dirty=true;
            }
        }
        settles=falling && !shed && !opening.taken && (!up || (always && pose.hunt<=.02f));
        // Trigger once on the rising edge, including each beat of a double twitch.
        int side=pose.earTwitch>.2f ? 1 : pose.earTwitch<-.2f ? -1 : 0;
        if (side && side!=twitchSide && settles && shown && shown->coated && shown->pile==pile)
            refresh|=Flick(side,now);
        twitchSide=side;
        grains.erase(std::remove_if(grains.begin(),grains.end(),[now](const Grain& g) {
            return g.Y(now-g.born)>=118 || g.Opacity(now-g.born)<=0;
        }),grains.end());
        if (!falling && !ledge.empty) {
            ledge.Melt(dt*6/25);
            dirty=true;
        }
        if (stroke && !opening.taken) refresh|=Brush(*stroke,now,room,dt);
        sinceShown+=dt;
        if (sinceShown>=.25) {
            sinceShown=0;
            refresh|=dirty;
            dirty=false;
        }
        if (refresh || shed) {
            if (Ready() && ledge.empty) shown.reset();
            else {
                auto next=std::make_shared<Scene>();
                next->pile=pile;
                next->shelf=shelf;
                next->coated=!Ready();
                next->cheek=shed ? departingCheek : cheek;
                next->heights=shed && shown && shown->shed && shown->pile==pile ?
                    shown->heights : pile->Heights(shed ? departing : coat);
                next->ledge=refresh || !shown ? ledge : shown->ledge;
                next->shed=shed;
                shown=next;
            }
        }
        double rate=flakes*std::clamp(fallingFor/ramp,.12,1.);
        // Each symmetric ease ramp contributes half its width to the density integral.
        if (shelf) rate *= (294.-20.-22.5)/(430.-75.-22.5);
        due=falling ? due+std::min(.3,elapsed)*rate : 0;
        while (due>=1) { --due; Spawn(now,room,top,shelf!=nullptr); }
        air.erase(std::remove_if(air.begin(),air.end(),[&](const Flake& f) {
            if (now-f.born<f.life) return false;
            Land(f,room);
            return true;
        }),air.end());
        if (shed) shed->Apply(pose);
    }
};

inline void DrawGrain(Gdiplus::Graphics& g,double x,double y,double r,double opacity=1) {
    double fade=opacity*std::clamp((118-y)/30,0.,1.);
    if (!fade) return;
    for (bool rim : {true,false}) {
        double radius=r+(rim?.4:0);
        Gdiplus::SolidBrush brush(Gdiplus::Color((UINT(fade*255*(rim?.35:.96))<<24)|(rim?0x8fa9c4u:0xffffffu)));
        g.FillEllipse(&brush,float(x-radius),float(y-radius),float(2*radius),float(2*radius));
    }
}

struct Point { double x,y,h,over=0; };
inline void Paint(Gdiplus::Graphics& g,const std::vector<Point>& run,bool coat) {
    if (run.size()<2) return;
    using namespace Gdiplus;
    std::vector<PointF> path(run.size()*2);
    for (int k=-1;k<=6;++k) {
        for (size_t i=0;i<run.size();++i) {
            auto p=run[i];
            double rim=k<0 ? std::min(.55,p.h*.3) : 0;
            double bottom=p.y+p.over;
            double top=p.y-p.h;
            // Carry the cool shading along the hanging edge instead of tracing the cat.
            double shade=bottom-(p.h+p.over)*(k/8.)-p.over*.45*(1-k/8.);
            path[i]={float(p.x),float((k>0 ? shade : top)-rim)};
            path[path.size()-1-i]={float(p.x),float(bottom+(coat?rim:0))};
        }
        SolidBrush brush(Color(k<0 ? 0xbf8fa9c4u : k==0 ? 0xffffffffu : 0x1fb9cfe6u));
        g.FillPolygon(&brush,path.data(),int(path.size()));
    }
}

inline void DrawLedge(Gdiplus::Graphics& g,const Scene& s,float room) {
    if (s.ledge.empty) return;
    g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    std::vector<Point> run;
    int piece=-1;
    for (int i=0;i<Ledge::count;++i) {
        double x=Ledge::X(i);
        if (!s.shelf) {
            if (x>=-room) run.push_back({x,cat::cornerY,s.ledge.h[i]});
            continue;
        }
        int j=Shelf::Index(x);
        if (j<0 || s.shelf->piece[j]<0) continue;
        if (piece!=s.shelf->piece[j]) {
            Paint(g,run,false);
            run.clear();
            piece=s.shelf->piece[j];
        }
        run.push_back({x,s.shelf->top[j],s.ledge.h[i]});
    }
    Paint(g,run,false);
}

inline void DrawCat(Gdiplus::Graphics& g,const cat::Pose& pose,const cat::SkinSpec& skin,
                    float headroom,const Snapshot& scene) {
    if (!scene || !scene->coated) return cat::Draw(g,pose,skin,headroom);
    const auto& p=*scene->pile;
    const auto& shed=scene->shed;
    auto now=p.SnowHead(pose,skin.longhair,headroom);
    auto layer=[&](bool head) {
        std::vector<Point> run;
        auto flush=[&] { if (run.size()>4) Paint(g,run,true); run.clear(); };
        for (int i=0;i<N;++i) {
            double h=scene->heights[i];
            double x=Coat::X(i), y=p.base[i];
            if (p.Tucked(i)) {
                y=p.body[i];
                h=head ? 0 : p.BackHeight(i,scene->heights);
            } else if (head!=p.head[i]) h=0;
            if (shed) {
                h*=1-Ease(shed->shake ? (shed->age-p.release[i])/.13 :
                                      shed->age/.9*1.3-.3*Hash(i/14));
            }
            if (h<=.05) { flush(); continue; }
            if (head) y=p.SurfaceY(i,now.gaze,false);
            if (!run.empty() && abs(run.back().y-y)>Pile::sheer) flush();
            if (head && !shed && pose.earTwitch!=0) {
                // Keep the remaining cap attached to the moving ear (cat::EarPoint).
                const int side=pose.earTwitch>0 ? 1 : -1;
                const double angle=p.rest.angle*.0174532925199433;
                const double c=cos(angle), s=sin(angle);
                const double localY=(y-p.rest.center.Y)*c-(x-p.rest.center.X)*s;
                const double tip=std::clamp((-localY-22)/17.,0.,1.);
                const double motion=abs(pose.earTwitch)*p.ear[side>0][i]*tip;
                x+=motion*(side*5.3*c-3.3*s);
                y+=motion*(side*5.3*s+3.3*c);
            }
            double over=p.contact[i]*std::min(1.,h/5);
            run.push_back({x,y,h,over});
        }
        flush();
    };
    cat::Draw(g,pose,skin,headroom,[&](auto&) { layer(false); },[&](auto&) {
        auto save=g.Save();
        g.TranslateTransform(now.center.X,now.center.Y);
        g.RotateTransform(now.angle-p.rest.angle);
        g.TranslateTransform(-p.rest.center.X,-p.rest.center.Y);
        layer(true);
        g.Restore(save);
        const double visibility=Pile::CheekVisibility(pose);
        if (scene->cheek.empty || !visibility) return;
        save=g.Save();
        auto frame=Move::CheekFrame(now,Pile::CheekSlip(pose));
        g.TranslateTransform(float(frame.x),float(frame.y));
        g.RotateTransform(now.angle-45);
        std::vector<Point> run;
        for (int i=0;i<Cheek::count;++i) {
            double h=visibility*p.CheekHeight(i,scene->cheek);
            if (shed) h*=1-Ease(shed->age/(shed->shake ? .3 : .9));
            if (h<=.05) { Paint(g,run,true); run.clear(); continue; }
            run.push_back({Cheek::X(i),p.SurfaceY(i,now.gaze,true),h,std::min(1.,h)});
        }
        Paint(g,run,true);
        g.Restore(save);
    });
    if (!shed) return;
    int n=0;
    for (int i=0;i<N;i+=2) {
        if (scene->heights[i]<=.8 || (!shed->shake && n++%5)) continue;
        auto r=[i](int j){return Hash(i*7+j);};
        double at=p.release[i]+.05*r(0), t=shed->age-at;
        if (t<=0) continue;
        double push=shed->shake ? 1 : .12;
        double vx=(sin(6.2831853*9.4*at)>0 ? 1 : -1)*(35+120*r(2))*(p.head[i]?1.15:.6);
        double x=Coat::X(i)-(p.head[i]?4:0)+push*vx*t*(1-.25*std::min(t,1.));
        double y=p.base[i]-scene->heights[i]*r(1)-(p.head[i]?5:0)-push*(25+95*r(3))*t+210*t*t;
        DrawGrain(g,x,y,.8+2.3*r(4)*r(5));
    }
}
} // namespace snow
