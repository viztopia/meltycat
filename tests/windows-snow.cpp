#include "../src/main.cpp"
#include <cassert>
#include <cstdio>
#include <fstream>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Data.Json.h>

namespace {
void CheckSharedSweep(const std::filesystem::path& file) {
    std::ifstream input(file,std::ios::binary);
    assert(input);
    std::string bytes(std::istreambuf_iterator<char>(input),{});
    auto replay=winrt::Windows::Data::Json::JsonObject::Parse(winrt::to_hstring(bytes));
    auto strokes=replay.GetNamedArray(L"strokes");
    assert(strokes.Size()==4);
    for (const auto& entry : strokes) {
        auto stroke=entry.GetObject();
        auto from=stroke.GetNamedArray(L"from"), to=stroke.GetNamedArray(L"to");
        const double seconds=stroke.GetNamedNumber(L"seconds");
        const int frames=int(std::lround(seconds*replay.GetNamedNumber(L"stepsPerSecond")));
        assert(frames>0);
        auto point=[&](int i) {
            auto axis=[&](unsigned j) {
                double a=from.GetNumberAt(j);
                return a+(to.GetNumberAt(j)-a)*(double(i)/frames);
            };
            return snow::Stroke::Position{axis(0),axis(1)};
        };
        snow::Weather trial;
        trial.ledge.h.fill(replay.GetNamedNumber(L"depth"));
        trial.ledge.empty=false;
        const double dt=seconds/frames;
        for (int i=0;i<frames;++i)
            trial.Sweep(trial.ledge,{point(i),point(i+1)},i*dt,230,dt);
        auto heights=stroke.GetNamedArray(L"heights");
        assert(heights.Size()>0);
        double error=0;
        for (const auto& value : heights) {
            auto pair=value.GetArray();
            error=std::max(error,std::abs(trial.ledge.Height(pair.GetNumberAt(0))-pair.GetNumberAt(1)));
        }
        printf("Shared %s: %u points, max error %.5f\n",
               winrt::to_string(stroke.GetNamedString(L"name")).c_str(),heights.Size(),error);
        assert(error<=replay.GetNamedNumber(L"tolerance") && trial.grains.size()<=60);
    }
}

// Reference columns from the 60 Hz macOS sweep, in cat coordinates.
void CheckSweep() {
    // Keep the original cases runnable until the shared replay lands on main.
    const std::filesystem::path replay="ambience/replays/brush.json";
    if (std::filesystem::exists(replay)) return CheckSharedSweep(replay);
    constexpr double expected[][5]={
        {-104, 6, 6, 6, 6},
        {-96, 3.29, 5.16, 6, 5.69},
        {-92, 0.79, 3.85, 6, 5.04},
        {-88, 0.06, 2.82, 6, 4.55},
        {-80, 0, 1.95, 6, 4.26},
        {-70, 0, 1.92, 5.94, 4.23},
        {-66, 0, 1.86, 5.01, 4.23},
        {-60, 0, 1.92, 4.5, 4.23},
        {-54, 0, 1.85, 5.32, 4.23},
        {-50, 0, 1.92, 6, 4.23},
        {-40, 0, 1.92, 6, 4.23},
        {-30, 0.3, 3.54, 6, 4.52},
        {-26, 2.04, 4.81, 6, 5.64},
        {-22, 5.54, 5.9, 6, 6},
        {-18, 6, 6, 6, 6},
    };
    const int frames[]={36,6,7,36};
    const double duration[]={.6,.1,.12,.6};
    for (int k=0;k<4;++k) {
        snow::Weather trial;
        trial.ledge.h.fill(6);
        trial.ledge.empty=false;
        const double dt=duration[k]/frames[k];
        auto point=[&](int i) {
            double t=double(i)/frames[k];
            return k==2 ? snow::Stroke::Position{-60,-140+400*t} :
                          snow::Stroke::Position{-90+60*t,k==3 ? 61. : 70.};
        };
        for (int i=0;i<frames[k];++i)
            trial.Sweep(trial.ledge,{point(i),point(i+1)},i*dt,230,dt);
        double error=0;
        for (auto& row : expected)
            error=std::max(error,std::abs(trial.ledge.Height(row[0])-row[k+1]));
        printf("Sweep %d: 15 points, max error %.5f, x=-60 %.3f\n",k,error,trial.ledge.Height(-60));
        assert(error<=.1 && trial.grains.size()<=60);
    }
}

void CheckSnowMenu(const SkinLibrary& skins) {
    namespace fs=std::filesystem;
    const auto root=fs::path("build")/("snow-settings-"+std::to_string(GetCurrentProcessId()));
    assert(fs::create_directory(root));
    Preferences settings(root,{});
    TrayMenu tray(skins,settings);
    assert(!tray.SnowEnabled());
    assert(settings.Save("atmosphere","unknown"));
    assert(!TrayMenu(skins,settings).SnowEnabled());
    for (size_t i=0;i<TrayMenu::LanguageCount();++i) {
        tray.SetLanguage(i);
        const bool tw=tray.Language()==L"zh-TW";
        const bool zh=tw || tray.Language()==L"zh-CN";
        const bool en=tray.Language()==L"en";
        for (bool enabled : {false,true}) {
            HMENU menu=tray.Create();
            assert(menu);
            wchar_t title[64]{};
            GetMenuStringW(menu, 1, title, 64, MF_BYPOSITION);
            assert(std::wstring_view(title) == tray.PerchLabels().title);
            assert(en || std::wstring_view(title) != L"Perch");
            int matches=0;
            for (int j=0;j<GetMenuItemCount(menu);++j) {
                wchar_t text[64]{};
                GetMenuStringW(menu,j,text,64,MF_BYPOSITION);
                if (!GetSubMenu(menu,j) || j < 2) continue;
                assert(*text);
                if (zh || en) assert(std::wstring_view(text)==(tw ? L"氛圍" : zh ? L"氛围" : L"Ambience"));
                ++matches;
                HMENU sub=GetSubMenu(menu,j);
                assert(sub && GetMenuItemCount(sub)==1);
                GetMenuStringW(sub,0,text,64,MF_BYPOSITION);
                assert(*text);
                if (zh || en) assert(std::wstring_view(text)==(zh ? L"下雪" : L"Snow"));
                assert(((GetMenuState(sub,0,MF_BYPOSITION)&MF_CHECKED)!=0)==enabled);
                tray.Select(GetMenuItemID(sub,0));
                assert(tray.SnowEnabled()!=enabled);
                Preferences reopened(root,{});
                assert(reopened.Read("atmosphere")== (enabled ? "none" : "snow"));
                assert(TrayMenu(skins,reopened).SnowEnabled()!=enabled);
            }
            DestroyMenu(menu);
            assert(matches==1);
        }
    }
    fs::remove(root/"meltycat"/"settings.txt");
    fs::remove(root/"meltycat");
    fs::remove(root);
    puts("PASS default off, unknown value, persistent single snow toggle in every tray language");
}

void CheckPerches(const SkinLibrary& skins) {
    namespace fs = std::filesystem;
    const auto root = fs::path("build") / ("perch-test-" + std::to_string(GetCurrentProcessId()));
    assert(fs::create_directory(root));
    Preferences settings(root, {});
    SkinLibrary cats(root / "skins");
    std::wstring error;
    auto catFile = ReadSkinFile("skins/black.meltycat", error);
    assert(catFile);
    const auto imported = cats.Import(*catFile, error);
    assert(imported);
    TrayMenu tray(cats, settings);
    tray.perches = PerchLibrary(root / "perches");
    assert(tray.Mode() == PerchMode::Off && tray.Spot().Default());
    assert(tray.perches.Builtins().size() == 6 && !PerchLibrary::Guide().empty());
    const auto menu = tray.Create();
    const auto catMenu = GetSubMenu(menu, 0);
    const auto original = tray.ActiveSkin();
    size_t count = 0;
    UINT custom = 0;
    for (int i = 0; i < GetMenuItemCount(catMenu); ++i) {
        const UINT command = GetMenuItemID(catMenu, i);
        const auto id = tray.SkinChoice(command);
        if (id.empty()) continue;
        assert(cats.Find(id) && !tray.PerchChoice(command));
        if (id == imported->id) custom = command;
        ++count;
    }
    assert(count == cats.Builtins().size() + 1 && custom);
    assert(tray.ActiveSkin() == original && settings.Read("skin").empty());
    assert(tray.Select(custom) == TrayMenu::Action::SkinChanged && tray.ActiveSkin() == imported->skin);
    assert(settings.Read("skin") == imported->id);
    assert(cats.Delete(imported->id));
    fs::remove(root / "skins");
    puts("PASS built-in and imported preview choices are read-only until selected");
    const auto shelf = GetSubMenu(menu, 1);
    assert(GetSubMenu(menu, 0) && shelf && GetSubMenu(menu, 2));
    assert(GetMenuState(shelf, 12, MF_BYPOSITION) & MF_GRAYED);
    Surface surface;
    for (UINT i = 0; i < 6; ++i) {
        const UINT command = GetMenuItemID(shelf, 4 + i);
        const auto& entry = tray.perches.Builtins()[i];
        assert(tray.PerchChoice(command) == &entry);
        tray.Select(command);
        assert(tray.Mode() == PerchMode::FullScreen && tray.ActivePerch() == entry.skin);
        assert(RenderShelf(surface, *entry.skin, 1, true));
        auto alpha = [&](int x, int y) { return surface.Pixels()[4*((y+44)*226+x+64)+3]; };
        assert(alpha(36, 79) > 0 && !alpha(-62, -43));
        if (i == 0) assert(alpha(-44,-24) && alpha(-40,-4));
    }
    tray.Select(GetMenuItemID(shelf, 2));
    tray.SetSpot({.3f,.7f}, true);
    Preferences reopened(root, {});
    TrayMenu saved(skins, reopened);
    assert(saved.Spot().x == .3f && saved.Spot().y == .7f && saved.Mode() == PerchMode::Always);
    assert(saved.PerchId() == "bark");
    tray.Select(GetMenuItemID(shelf, 12));
    assert(tray.Spot().Default());
    DestroyMenu(menu);

    auto text = ReadSkinFile("perches/maple.meltyperch", error);
    assert(text && cat::IsPerch(*text) && !cat::ParseSkin(*text, error));
    auto entry = tray.perches.Import(*text, error);
    assert(entry && PerchLibrary(root / "perches").Find(entry->id));
    assert(tray.perches.Delete(entry->id));
    const std::string header = R"({"format":"meltycat-perch","formatVersion":1,"name":"test","shapes":[)";
    assert(!cat::ParsePerch(header + "]}", error));
    std::string many = header;
    for (int i=0; i<201; ++i) many += R"({"path":"M0 0L1 1Z","color":"#abcdef"},)";
    many.pop_back();
    assert(!cat::ParsePerch(many + "]}", error) && error.find(L"200") != std::wstring::npos);
    assert(IsSkinFile("test.MELTYPERCH") && IsSkinFile("test.json") && IsSkinFile("test.meltycat"));

    const RECT room{-1920,0,0,1080};
    const auto monitor = MonitorFromPoint({}, MONITOR_DEFAULTTOPRIMARY);
    Placement p;
    assert(PlaceOnShelf(nullptr, monitor, room, 1.5f, {.3f,.7f}, p));
    assert(!cardboard::Cells(p.BoxRoom()) && p.GuestRoom() == 54 - encounters::crabWidth);
    const perch::Bounds bounds(room, 1.5f);
    auto back = bounds.Spot(bounds.Corner({.3f,.7f}), {});
    assert(std::abs(back.x-.3f)<.001f && std::abs(back.y-.7f)<.001f);
    assert(!PlaceOnShelf(nullptr, monitor, {0,0,287,234}, 1, {}, p));
    assert(!PlaceOnShelf(nullptr, monitor, {0,0,288,233}, 1, {}, p));
    assert(PlaceOnShelf(nullptr, monitor, {0,0,288,234}, 1, {}, p));
    assert(p.origin.x == 64 && p.origin.y + p.topPadding == 44);
    assert(snow::Density(-94,true)==0 && snow::Density(-54,true)==1);
    fs::remove(root/"perches");
    fs::remove(root/"meltycat"/"settings.txt");
    fs::remove(root/"meltycat");
    fs::remove(root);
    puts("PASS perch artwork, imports, menu, settings, placement and snow");
}

void CheckSnowAtBobble(const SkinLibrary& skins) {
    snow::Coat coat;
    coat.empty=false;
    coat.h.fill(10.);
    const auto plain=snow::Pile(*skins.Find("black")).Heights(coat);
    const double limit=*std::max_element(plain.begin(),plain.end());

    std::wstring error;
    const auto ball=cat::ParseSkin(R"({
        "format":"meltycat-skin","formatVersion":1,"name":"Bobble","body":"shorthair",
        "palette":{"coat":"#19191D","iris":"#CFF54F","pupil":"#19191D","eyelid":"#9AAB4F",
                   "whisker":"#9FA2A5","crease":"#838A8C","mouth":"#702A36"},
        "marks":[],"accessories":[{"part":"head","space":"head","color":"#FFFFFF",
            "path":"M 35 -42 C 35 -49 46 -49 46 -42 C 46 -35 35 -35 35 -42 Z"}]
    })",error);
    assert(ball);
    const snow::Pile pile(*ball);
    const auto heights=pile.Heights(coat);
    bool found=false;
    for (int i=1;i<snow::N;++i) {
        if (pile.base[i]==snow::Pile::none || pile.base[i-1]==snow::Pile::none ||
            pile.base[i]-pile.base[i-1]<=9) continue;
        found=true;
        for (int j=i;j<snow::N && snow::Coat::X(j)-snow::Coat::X(i)<20;++j)
            assert(heights[j]<=limit);
    }
    assert(found);
    const auto hat=cat::ParseSkin(ReadSkinFile("tests/skins/christmas-orange.meltycat",error).value(),error);
    assert(hat);
    auto uni=*skins.Find("tuxedo");
    for (const auto& accessory:hat->accessories)
        if (accessory.mark.part==cat::Part::Head) uni.accessories.push_back(accessory);
    assert(!uni.accessories.empty());
    const auto capped=snow::Pile(uni).Heights(coat);
    assert(*std::max_element(capped.begin(),capped.end())<13);
    puts("PASS snow stays below the bobble on the back");
}

void CheckSnow() {
    CheckSweep();
    SkinLibrary skins(std::filesystem::path{});
    CheckSnowAtBobble(skins);
    CheckSnowMenu(skins);
    CheckPerches(skins);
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
        const auto original=trial.coat.h;
        assert(!trial.Brush({{105,40},{105,40}},now,230,.03));
        assert(!trial.Brush({{-70,69},{-69.9f,69}},now,230,.03));
        assert(!trial.Brush({{-90,45},{-30,45}},now,230,.03));
        assert(!trial.Brush({{-90,89},{-30,89}},now,230,.03));
        assert(trial.coat.h==original && trial.ledge.h==w.ledge.h);
        auto reverse=trial;
        assert(reverse.Brush({{-35,69},{-80,69}},now,230,.08));
        assert(!reverse.grains.empty());
        for (const auto& f : reverse.grains) assert(f.vx<0 && f.vy<0);
        for (int i=0;i<20;++i) {
            float x=99.f+i*1.5f;
            trial.Advance(now+i/60.,true,pose,opening,black,230,-98,snow::Stroke({x,41},{x+1.5f,41}));
            if (i==0) assert(trial.shown->heights[200]<w.shown->heights[200]);
        }
        assert(trial.coat.Height(119)<1 && trial.shown->heights[238]<1);
        assert(!trial.grains.empty() && trial.grains.size()<=60);
        for (const auto& f : trial.grains) assert(f.Y(.05)<f.y);
        assert(trial.coat.Height(50)==w.coat.Height(50));
        assert(trial.ledge.h==w.ledge.h && !trial.shed);
        auto waking=trial;
        const auto remaining=trial.coat.h;
        auto awake=pose;
        awake.alert=1;
        waking.Advance(now+.35,false,awake,opening,black,230,-98,snow::Stroke({-90,69},{-80,69}));
        assert(waking.shed && waking.departing.h==remaining && waking.ledge.Height(-85)<4);
        waking.Advance(now+3,false,awake,opening,black,230,-98);
        assert(waking.grains.empty());
        for (int i=20;i<5420;++i) trial.Advance(now+i/60.,true,pose,opening,black,230,-98);
        assert(trial.coat.Height(119)>8 && trial.grains.empty());
        trial=w;
        trial.due=0;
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
        printf("PASS timed sweep, refill, wake and unchanged airborne trajectories\n");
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
