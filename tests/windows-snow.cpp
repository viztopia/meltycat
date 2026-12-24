#include "../src/main.cpp"
#include <cassert>
#include <cstdio>

namespace {
void CheckSnow() {
    SkinLibrary skins(std::filesystem::path{});
    auto black = skins.Find("black");
    snow::Weather w;
    w.random.seed(33);
    w.settles = true;
    w.Land({90,0,0,1.4,0,0,0,0,snow::Ground::Cat}, 230);
    assert(abs(w.coat.Height(90)-.8183)<.001);
    assert(w.coat.Height(70)==0 && w.coat.Height(110)==0);
    w.Land({-50,0,0,1.4,0,0,0,0,snow::Ground::Edge}, 230);
    assert(abs(w.ledge.Height(-50)-.4236)<.001);
    snow::Opening opening;
    cat::Pose pose{};
    w.Advance(0,false,pose,opening,black,230,-98);
    w.Stop();
    opening.Update(true,w.Ready());
    assert(!opening.holding);
    opening.Update(false,true);
    double now=0;
    auto tick = [&](bool asleep, bool taken, float alert=0) {
        pose={};
        pose.tailDirection=1;
        pose.alert=alert;
        opening.Update(taken,w.Ready());
        w.Advance(now,asleep,pose,opening,black,230,-98);
        now+=1./30;
    };
    for (int i=0;i<180;++i) tick(false,false,1);
    assert(w.air.empty() && !w.shown);
    for (int i=0;i<1950;++i) {
        tick(true,false);
        if (i==30) assert(!w.air.empty() && !w.shown && w.coat.empty && w.ledge.empty);
        if (i==900) {
            printf("30 s depth %.3f\n",w.Depth());
            assert(w.Depth()>3 && w.Depth()<7);
        }
    }
    printf("65 s depth %.3f\n",w.Depth());
    assert(w.Depth()>9 && !w.ledge.empty);
    {
        auto trial=w;
        trial.air.clear();
        trial.due=0;
        const snow::Stroke back({96,40},{138,40}), ledge({-80,69},{-35,69});
        const auto original=trial.coat.h;
        assert(!trial.Brush({{105,40},{105,40}},now,230,.03));
        assert(!trial.Brush(back,now,230,.5));
        assert(trial.coat.h==original);
        trial.Advance(now,true,pose,opening,black,230,-98,back);
        assert(trial.coat.Height(119)<1 && trial.shown->heights[238]<1);
        assert(trial.random==w.random);
        for (const auto& f : trial.air) {
            assert(f.ground==snow::Ground::Air && f.vx>0 && f.Y(.05)>f.top && f.life<.27);
        }
        assert(trial.coat.Height(50)==w.coat.Height(50) && !trial.air.empty());
        assert(trial.ledge.h==w.ledge.h && !trial.shed);
        auto reverse=trial;
        reverse.air.clear();
        assert(reverse.Brush({{-35,69},{-80,69}},now,230,.03));
        assert(!reverse.air.empty());
        for (const auto& f : reverse.air) assert(f.vx<0);
        assert(trial.Brush(ledge,now,230,.03));
        assert(trial.ledge.Height(-55)<1 && trial.ledge.h==reverse.ledge.h);
        assert(trial.ledge.Height(-110)==w.ledge.Height(-110));
        trial.air={{-60,-50,20,1.2,1.4,5,6,now,snow::Ground::Edge}};
        auto control=trial;
        for (int i=1;i<=30;++i) {
            double time=now+i*.03;
            float y=float(trial.air[0].Y(time-now));
            trial.Advance(time,true,pose,opening,black,230,-98,snow::Stroke({-80,y},{-40,y}));
            control.Advance(time,true,pose,opening,black,230,-98);
            assert(trial.air.size()==control.air.size());
            for (size_t j=0;j<trial.air.size();++j) {
                const auto& f=trial.air[j];
                const auto& ref=control.air[j];
                assert(f.X(time-f.born)==ref.X(time-ref.born) && f.Y(time-f.born)==ref.Y(time-ref.born));
                assert(f.life==ref.life && f.ground==ref.ground);
            }
        }
        assert(trial.coat.h==control.coat.h && trial.ledge.h==control.ledge.h);
        trial.Leave();
        assert(trial.air.empty() && trial.ledge.empty);
        printf("PASS single-pass sweep and unchanged airborne trajectories\n");
    }
    // With no new landings the surface stays fixed. A flick only disturbs its own ear.
    for (int side : {-1,1}) {
        auto trial=w;
        trial.air.clear();
        trial.due=0;
        trial.dirty=false;
        auto before=trial.coat.h;
        auto still=trial.shown;
        auto sleeping=pose;
        trial.Advance(now,true,sleeping,opening,black,230,-98);
        assert(trial.shown==still && trial.coat.h==before);
        sleeping.earTwitch=float(side);
        trial.Advance(now,true,sleeping,opening,black,230,-98);
        assert(!trial.shed && trial.shown!=still && trial.coat.h!=before);
        assert(!trial.air.empty() && trial.air.size()<=5);
        for (const auto& f : trial.air) {
            assert(f.ground==snow::Ground::Air && f.vx*side>0);
            assert(f.Y(.05)<f.top && f.Y(f.life)>f.top);
        }
        for (int i=0;i<snow::N;++i) if (before[i]!=trial.coat.h[i]) {
            assert(trial.pile->head[i] && (snow::Coat::X(i)-55)*side>0);
        }
        const auto after=trial.coat.h;
        const auto crumbs=trial.air.size();
        trial.Advance(now+.02,true,sleeping,opening,black,230,-98);
        assert(trial.coat.h==after && trial.air.size()==crumbs);
        printf("Ear %d released %zu crumbs\n",side,crumbs);
    }
    std::wstring error;
    auto hat=cat::ParseSkin(ReadSkinFile(L"tests/skins/christmas-orange.meltycat",error).value(),error);
    const Skin dressed=std::make_shared<cat::SkinSpec>(hat.value());
    for (auto skin : {black,skins.Find("ragdoll"),skins.Find("maine-coon"),dressed}) {
        w.Advance(now,true,pose,opening,skin,230,-98);
        auto& pile=*w.pile;
        assert(w.shown->pile==w.pile);
        for (int x : {40,60,80,100,120,140}) printf("%.2f ",pile.base[2*x]);
        puts("");
        if (skin==black) {
            assert(abs(pile.base[80]-31.28)<1 && abs(pile.base[160]-14.19)<1);
            assert(abs(pile.rest.center.X-61.5)<.1);
        }
        Surface s;
        Placement p{nullptr,{500,200},1,1,24,300,{0,0,1200,900}};
        DisplayedFrame frame{p,pose,skin,true,255,{},{},{},{},w.shown};
        assert(frame.LeftOutset()==200 && RenderCat(s,frame));
        assert(s.Size().cx==cat::width+200);
    }
    tick(true,true);
    assert(opening.holding && w.shed && w.shed->shake);
    for (int i=0;i<59;++i) {
        tick(true,true);
        assert(opening.holding && pose.eyeOpen==0);
    }
    for (int i=0;i<4;++i) tick(true,true);
    assert(!opening.holding && w.Ready());
    for (int i=0;i<300;++i) tick(false,true,1);
    assert(w.falling && w.Ready());
    w.Leave();
    assert(w.air.empty() && w.ledge.empty);
    tick(true,false);
    w.Land({90,0,0,1.4,0,0,0,0,snow::Ground::Cat},230);
    tick(false,false,1);
    assert(w.shed && !w.shed->shake);
    for (int i=0;i<30;++i) tick(false,false,1);
    assert(w.Ready());
    w.Stop();
    assert(!w.shown && w.air.empty());
}
}

int main() {
    Gdiplus::GdiplusStartupInput input;
    ULONG_PTR token=0;
    if (FAILED(RoInitialize(RO_INIT_SINGLETHREADED))) return 1;
    if (Gdiplus::GdiplusStartup(&token,&input,nullptr)!=Gdiplus::Ok) return 1;
    CheckSnow();
    Gdiplus::GdiplusShutdown(token);
    RoUninitialize();
    puts("PASS snow");
}
