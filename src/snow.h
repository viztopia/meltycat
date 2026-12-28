#pragma once
#include "cat.h"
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
using Coat = Bed<0,170,2>;
using Ledge = Bed<-230,cat::cornerX,1>;
using Profile = Coat::Values;
constexpr int N = Coat::count;

struct Pile {
    Profile base{}, hold{}, release{}, texture{}, contact{};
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
        Profile body{}, face{};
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
        for (int i=0;i<N;++i) hold[i]*=Ease((i-first)/20.)*Ease((last+11-i)/28.);
        hold=Blur(hold,[](int){return 4.;},true);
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
    std::shared_ptr<const Pile> pile;
    Profile heights{};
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
    double X(double t) const { return x+vx*t*(1-.25*std::min(t,1.)); }
    double Y(double t) const { return y+vy*t+210*t*t; }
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

    int twitchSide=0;
    bool Ready() const { return coat.empty && !shed; }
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
        departing={};
        shed.reset();
        twitchSide=0;
        falling=settles=dirty=false;
        fallingFor=sinceShown=0;
        last=-1;
    }
    void Land(const Flake& f,double room) {
        double x=f.X(f.life);
        double share=332.5*f.radius*f.radius/(18*2.16);
        if (f.ground==Ground::Cat && settles) {
            coat.Land(x,share*10/(48*.75),[](double){return 10.;});
            dirty=true;
        } else if (f.ground==Ground::Edge && x>=-room && x<=cat::cornerX) {
            ledge.Land(x,share*6/40,[room](double p) {
                return 6*Density(p)*(1+.13*sin(p*.085+.6)+.07*sin(p*.21+2))
                       *Ease((p+room)/8)*Ease((cat::cornerX-p)/8);
            });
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
            double y=pile->base[i]-shown->heights[i]*(.55+.45*pick());
            double radius=.9+std::min(1.1,lost/20)*pick();
            air.push_back({Coat::X(i),y,-25-45*pick(),radius,0,0,.42+.22*pick(),now,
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
        const int first=Surface::Index(std::min(stroke.x,stroke.x+stroke.dx)-Stroke::reach);
        const int lastColumn=Surface::Index(std::max(stroke.x,stroke.x+stroke.dx)+Stroke::reach);
        bool changed=false;
        for (int i=std::max(0,first);i<=std::min(Surface::count-1,lastColumn);++i) {
            double& depth=bed.h[i];
            if (depth<=0) continue;
            const double x=bed.X(i);
            double bottom=cat::cornerY, height=depth;
            if constexpr (std::is_same_v<Surface,Coat>) {
                bottom=pile->base[i];
                height=shown->heights[i];
            } else if (x < -room) continue;
            const double taken=stroke.Taken(x,bottom-height,bottom,dt);
            if (taken<=0) continue;
            const double before=depth;
            depth*=1-taken;
            if (depth<.05) depth=0;
            Scatter(stroke,dt,now,x,bottom-height,(before-depth)*Surface::step);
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
        if (settles && shown->coated && !shown->shed)
            changed|=Sweep(coat,stroke,now,room,dt);
        return changed;
    }
    void Spawn(double now,double room,double top,bool perch=false) {
        auto pick=[&]{return std::generate_canonical<double,53>(random);};
        double x;
        do { x=perch ? -94+294*pick() : -230+430*pick(); } while (pick()>Density(x,perch));
        double u=pick(), r=.9+1.5*u*u, speed=17+17*pick();
        int i=Coat::Index(x);
        double y=cat::cornerY;
        Ground ground=Ground::Air;
        if (i>=0 && i<N && pile->base[i]!=Pile::none) {
            if (pick()>=.25) {
                ground=Ground::Cat;
                y=pile->base[i]-(shown && !shown->shed ? shown->heights[i] : 0);
            }
        } else if (x < -room || x>cat::cornerX) y+=48;
        else {
            ground=Ground::Edge;
            y-=ledge.Height(x);
        }
        air.push_back({x,top,speed,r,pick()*6.2831853,2+4*pick(),std::max(10.,y-r-top)/speed,now,ground});
    }
    void Advance(double now,bool asleep,cat::Pose& pose,const Opening& opening,
                 const std::shared_ptr<const cat::SkinSpec>& current,double room,double top,
                 std::optional<Stroke> stroke=std::nullopt,bool perch=false) {
        double elapsed=last<0 ? 0 : std::max(0.,now-last), dt=std::min(.1,elapsed);
        last=now;
        falling=asleep || (falling && opening.taken);
        fallingFor=falling ? fallingFor+dt : 0;
        bool refresh=false;
        if (skin!=current && (falling || shown || shed || !coat.empty)) {
            skin=current;
            pile=std::make_shared<Pile>(*skin);
            refresh=true;
        }
        if (shed) {
            shed->age+=dt;
            if (pose.alert>.02f) shed->lying=false;
            if (shed->age>=shed->Duration()) {
                shed.reset();
                departing={};
                refresh=true;
            }
        } else if ((opening.holding || pose.alert>.02f) && !coat.empty) {
            shed=Shed{Depth()>=2,pose.alert<=.02f};
            departing=coat;
            coat={};
            refresh=true;
        }
        settles=falling && !shed && !opening.taken && pose.alert<=.02f;
        // Trigger once on the rising edge, including each beat of a double twitch.
        int side=pose.earTwitch>.2f ? 1 : pose.earTwitch<-.2f ? -1 : 0;
        if (side && side!=twitchSide && settles && shown && shown->coated && shown->pile==pile)
            refresh|=Flick(side,now);
        twitchSide=side;
        grains.erase(std::remove_if(grains.begin(),grains.end(),[now](const Grain& g) {
            return g.Y(now-g.born)>=118;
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
            if (coat.empty && !shed && ledge.empty) shown.reset();
            else {
                auto next=std::make_shared<Scene>();
                next->pile=pile;
                next->coated=shed || !coat.empty;
                next->heights=shed && shown && shown->shed && shown->pile==pile ?
                    shown->heights : pile->Heights(shed ? departing : coat);
                next->ledge=refresh || !shown ? ledge : shown->ledge;
                next->shed=shed;
                shown=next;
            }
        }
        double rate=18*std::clamp(fallingFor/12,.12,1.);
        // Each symmetric ease ramp contributes half its width to the density integral.
        if (perch) rate *= (294.-20.-22.5)/(430.-75.-22.5);
        due=falling ? due+std::min(.3,elapsed)*rate : 0;
        while (due>=1) { --due; Spawn(now,room,top,perch); }
        air.erase(std::remove_if(air.begin(),air.end(),[&](const Flake& f) {
            if (now-f.born<f.life) return false;
            Land(f,room);
            return true;
        }),air.end());
        if (shed) shed->Apply(pose);
    }
};

inline void DrawGrain(Gdiplus::Graphics& g,double x,double y,double r) {
    double fade=std::clamp((118-y)/30,0.,1.);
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
    for (int i=0;i<Ledge::count;++i) if (Ledge::X(i)>=-room)
        run.push_back({Ledge::X(i),cat::cornerY,s.ledge.h[i]});
    Paint(g,run,false);
}

inline void DrawCat(Gdiplus::Graphics& g,const cat::Pose& pose,const cat::SkinSpec& skin,
                    float headroom,const Snapshot& scene) {
    if (!scene || !scene->coated) return cat::Draw(g,pose,skin,headroom);
    const auto& p=*scene->pile;
    const auto& shed=scene->shed;
    auto layer=[&](bool head) {
        std::vector<Point> run;
        auto flush=[&] { if (run.size()>4) Paint(g,run,true); run.clear(); };
        for (int i=0;i<N;++i) {
            double h=scene->heights[i];
            if (shed) {
                if (head!=p.head[i]) h=0;
                else h*=1-Ease(shed->shake ? (shed->age-p.release[i])/.13 :
                                      shed->age/.9*1.3-.3*Hash(i/14));
            }
            if (h<=.05) { flush(); continue; }
            if (!run.empty() && abs(run.back().y-p.base[i])>Pile::sheer) flush();
            double x=Coat::X(i), y=p.base[i];
            if (!shed && pose.earTwitch!=0) {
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
    cat::Draw(g,pose,skin,headroom,[&](auto&) { if (shed) layer(false); },[&](auto&) {
        auto save=g.Save();
        if (shed) {
            auto now=cat::StockHead(pose,skin.longhair);
            g.TranslateTransform(now.center.X,now.center.Y);
            g.RotateTransform(now.angle-p.rest.angle);
            g.TranslateTransform(-p.rest.center.X,-p.rest.center.Y);
        }
        layer(true);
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
