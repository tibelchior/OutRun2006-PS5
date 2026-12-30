#pragma once
// Port enhancement: DualSense adaptive triggers and light bar, driven by what the car is doing.
// Settings are options.ini keys (below), read with the tweaks at start and changed by the Options
// menu; a missing or broken line keeps the built-in value. The triggers need VIBRATION on.
// Game thread only.
//   car_event / car_wheels   each frame the player car runs
//   square_drift()           the Square drift button was pressed
//   tick                     once per host frame; sends a change to the pad
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <functional>
#include <map>
#include <string>

namespace outrun::enhancements::drive_feel {
// Trigger modes of scePadSetTriggerEffect: 0 off, 1 feedback (position, strength),
// 3 vibration (position, amplitude, frequency). Positions 0..9, strengths 0..8.
struct Effect {
    std::uint8_t mode{},p0{},p1{},p2{};
    bool operator!=(const Effect& o)const{return mode!=o.mode||p0!=o.p0||p1!=o.p1||p2!=o.p2;}
};
struct Colour { std::uint8_t r{},g{},b{}; };
struct State { Effect l2,r2;Colour light;bool light_on{true}; };
enum class Event : std::uint8_t { None, Crash, Gear, Drift };

struct Key { const char* key;int value,max;const char* help; };
inline constexpr Key Keys[]{
    {"adaptive_triggers",1,1,"DualSense adaptive triggers driven by the car; needs vibration=1 (0: off)."},
    {"adaptive_triggers_strength",100,100,"Adaptive trigger strength in percent, 0..100."},
    {"trigger_gear_strength",8,8,"Gear change kick on R2, strength 0..8 (0: off)."},
    {"trigger_gear_frequency",12,255,"Gear kick buzzes per second."},
    {"trigger_gear_ms",90,5000,"Gear kick length in milliseconds."},
    {"trigger_crash_strength",8,8,"Crash or hard wall hit, both triggers, 0..8 (0: off)."},
    {"trigger_crash_frequency",14,255,"Crash buzzes per second."},
    {"trigger_crash_ms",300,5000,"Crash length in milliseconds."},
    {"trigger_drift_strength",3,8,"Drift buzz on L2, 0..8 (0: off)."},
    {"trigger_drift_frequency",40,255,"Drift buzzes per second."},
    {"trigger_lockup_strength",5,8,"Wheels locking under braking, L2, 0..8 (0: off)."},
    {"trigger_lockup_frequency",25,255,"Lock-up buzzes per second."},
    {"trigger_lockup_slip",25,100,"How locked a wheel is, in percent, before the lock-up buzz starts."},
    {"trigger_brake_resistance",5,8,"L2 resistance when nothing else is happening, 0..8."},
    {"trigger_throttle_resistance",2,8,"R2 resistance when nothing else is happening, 0..8."},
    {"square_drift_l2_click_strength",8,8,"L2 click on the Square drift button, 0..8 (0: no click)."},
    {"square_drift_l2_click_ms",120,5000,"L2 click length in milliseconds."},
    {"square_drift_r2_light_ms",500,5000,"How long R2 goes light on the Square drift button, milliseconds (0: not)."},
    {"light_bar",1,1,"Light bar red in the last seconds of the countdown (0: off)."},
    {"light_bar_warning_seconds",5,99,"Seconds left when the light bar turns red."},
};
struct ColourKey { const char* key;const char* value;const char* help; };
inline constexpr ColourKey ColourKeys[]{
    {"light_bar_colour","0,0,255","Light bar colour while racing, red,green,blue."},
    {"light_bar_warning_colour","255,0,0","Light bar colour in the last seconds, red,green,blue."},
};
inline bool parse_colour(const std::string& s,Colour& c){
    int r,g,b;if(std::sscanf(s.c_str(),"%d,%d,%d",&r,&g,&b)!=3)return false;
    c={std::uint8_t(std::clamp(r,0,255)),std::uint8_t(std::clamp(g,0,255)),std::uint8_t(std::clamp(b,0,255))};return true;
}
struct Settings {
    std::map<std::string,int> v;
    Colour normal{0,0,255},warning{255,0,0};
    Settings(){for(const auto& k:Keys)v[k.key]=k.value;}
    int get(const char* k)const{const auto i=v.find(k);return i==v.end()?0:i->second;}
    // One options.ini line's key and value; other keys are left alone.
    void set(const std::string& key,const std::string& value){
        if(key=="light_bar_colour"){parse_colour(value,normal);return;}
        if(key=="light_bar_warning_colour"){parse_colour(value,warning);return;}
        for(const auto& k:Keys)if(key==k.key){
            char* end=nullptr;const long n=std::strtol(value.c_str(),&end,10);
            if(end!=value.c_str()&&n>=0&&n<=k.max)v[key]=int(n);
            return;
        }
    }
};
inline Settings parse(std::istream& in){
    Settings s;std::string line;
    while(std::getline(in,line)){
        line.erase(std::remove_if(line.begin(),line.end(),[](unsigned char c){return c==' '||c=='\t'||c=='\r';}),line.end());
        if(line.empty()||line[0]=='#')continue;
        const auto eq=line.find('=');if(eq!=std::string::npos)s.set(line.substr(0,eq),line.substr(eq+1));
    }
    return s;
}

class DriveFeel {
public:
    using Output=std::function<void(const State&)>;
    void load(const std::string& path){std::ifstream f(path);if(f)settings_=parse(f);}
    int get(const char* key)const{return settings_.get(key);}
    void set(const char* key,int value){settings_.set(key,std::to_string(value));}
    // RESET: the key back to its default; false when it is not one of ours.
    bool reset_key(const std::string& key,std::string& value){
        for(const auto& k:Keys)if(key==k.key){set(k.key,k.value);value=std::to_string(k.value);return true;}
        return false;
    }
    void set_output(Output o){output_=std::move(o);sent_=false;}
    static std::uint64_t now_ms(){
        return std::uint64_t(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
    }
    void car_event(Event e,std::uint64_t now=now_ms()){
        fed_=now;
        if(e==Event::Gear)gear_until_=now+std::uint64_t(settings_.get("trigger_gear_ms"));
        else if(e==Event::Crash){if(now>=crash_until_)crash_until_=now+std::uint64_t(settings_.get("trigger_crash_ms"));}
        else if(e==Event::Drift)drift_until_=now+80u;
    }
    // slip: the worst wheel's lock ratio (0 rolling .. 1 locked); braking.
    void car_wheels(float slip,bool braking,std::uint64_t now=now_ms()){
        fed_=now;
        locking_=braking&&slip*100.f>=float(settings_.get("trigger_lockup_slip"));
    }
    void square_drift(std::uint64_t now=now_ms()){
        click_until_=now+std::uint64_t(settings_.get("square_drift_l2_click_ms"));
        light_until_=now+std::uint64_t(settings_.get("square_drift_r2_light_ms"));
    }
    // mode: the game's mode (16 driving, 20 time over, 32 menus); time: race frames left (60 a second).
    State compose(std::uint32_t mode,std::int32_t time,bool finished,std::uint64_t now,bool vibration=true){
        State st;
        const bool driving=mode==16u&&now-fed_<150u;
        if(driving&&vibration&&settings_.get("adaptive_triggers")&&settings_.get("adaptive_triggers_strength")){
            const int percent=settings_.get("adaptive_triggers_strength");
            const auto scaled=[&](const char* strength){
                const int a=std::min(8,settings_.get(strength));return a?std::max(1,(a*percent+50)/100):0;};
            const auto buzz=[&](const char* strength,const char* frequency)->Effect{
                const int a=scaled(strength),f=std::min(255,settings_.get(frequency));
                return a&&f?Effect{3,0,std::uint8_t(a),std::uint8_t(f)}:Effect{};};
            const auto push=[&](const char* strength,int position)->Effect{
                const int a=scaled(strength);
                return a?Effect{1,std::uint8_t(position),std::uint8_t(a),0}:Effect{};};
            const auto on=[&](const char* key){return settings_.get(key)>0;};
            if(now<crash_until_&&on("trigger_crash_strength"))st.l2=st.r2=buzz("trigger_crash_strength","trigger_crash_frequency");
            else{
                if(now<click_until_&&on("square_drift_l2_click_strength"))st.l2=push("square_drift_l2_click_strength",0);
                else if(locking_&&on("trigger_lockup_strength"))st.l2=buzz("trigger_lockup_strength","trigger_lockup_frequency");
                else if(now<drift_until_&&on("trigger_drift_strength"))st.l2=buzz("trigger_drift_strength","trigger_drift_frequency");
                else st.l2=push("trigger_brake_resistance",2);
                if(now<gear_until_&&on("trigger_gear_strength"))st.r2=buzz("trigger_gear_strength","trigger_gear_frequency");
                else if(now<light_until_)st.r2=Effect{};
                else st.r2=push("trigger_throttle_resistance",1);
            }
        }
        // Light bar: red in the last seconds; it stays red when the time runs out, until the menus
        // (or a checkpoint tops the time up).
        const std::int32_t warn=settings_.get("light_bar_warning_seconds")*60;
        if(mode==32u||(finished&&time>0))red_=false;
        else if(mode==16u){
            if(time>0)red_=time<=warn;
        }else if(mode==20u)red_=true;
        st.light=red_?settings_.warning:settings_.normal;
        st.light_on=settings_.get("light_bar")!=0;
        return st;
    }
    void tick(std::uint32_t mode,std::int32_t time,bool finished,bool vibration){
        if(!output_)return;
        const auto now=now_ms();
        const State st=compose(mode,time,finished,now,vibration);
        const bool changed=!sent_||st.l2!=last_.l2||st.r2!=last_.r2||st.light.r!=last_.light.r||
            st.light.g!=last_.light.g||st.light.b!=last_.light.b||st.light_on!=last_.light_on;
        if(changed||now-sent_at_>1000u){output_(st);last_=st;sent_=true;sent_at_=now;}
    }
private:
    Settings settings_;
    Output output_;
    State last_{};
    bool sent_{},locking_{},red_{};
    std::uint64_t fed_{},drift_until_{},gear_until_{},crash_until_{},click_until_{},light_until_{},sent_at_{};
};
inline DriveFeel& drive_feel(){static DriveFeel d;return d;}
}
