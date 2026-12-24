#pragma once
#include "box_input.h"
#include "cardboard_renderer.h"
#include <chrono>
#include <cmath>

namespace cardboard {
class Stage {
    using Clock = std::chrono::steady_clock;
    std::optional<Visit> visit_;
    Clock::time_point origin_{};
    bool asleep_ = false, longhair_ = false;
    std::optional<double> ended_;
    std::optional<Scene> visible_;
    double grab_ = 0;
    int lastX_ = 0;
    float scale_ = 1;
    Input input_;

    double Time(Clock::time_point now = Clock::now()) const {
        return std::max(visit_->now, std::chrono::duration<double>(now - origin_).count());
    }

  public:
    Stage() {
        input_.take = [this](int x) {
            if (!visit_ || ended_ || !visible_ || !visit_->Take(Time(), longhair_, &*visible_))
                return false;
            lastX_ = x;
            grab_ = visit_->x - x / double(scale_);
            return true;
        };
        input_.move = [this](int x) {
            if (lastX_ == x)
                return;
            lastX_ = x;
            visit_->Move(grab_ + x / double(scale_), Time());
        };
        input_.finish = [this](bool cancel) { visit_->Finish(Time(), cancel); };
    }
    bool Active() const { return visit_.has_value(); }
    void HoldStart(Clock::time_point now) { origin_ = now; }
    bool Sleeping() const { return Active() && asleep_; }
    bool Held() const { return input_.Held(); }
    void CancelDrag() { input_.End(true); }
    void CheckButton() {
        if (Held() && !(GetAsyncKeyState(GetSystemMetrics(SM_SWAPBUTTON) ? VK_RBUTTON : VK_LBUTTON) & 0x8000))
            input_.End(true);
    }
    void Start(int limit, bool asleep, Clock::time_point now) {
        if (!limit || Active())
            return;
        visit_.emplace(limit);
        origin_ = now;
        asleep_ = asleep;
        ended_.reset();
    }
    // Return true once when a sleep visit leaves, including an interrupted one.
    bool Advance(Clock::time_point now, int cells, bool available, bool wake) {
        if (!visit_)
            return false;
        double t = Time(now);
        if (!available || cells < visit_->capacity || (asleep_ && wake)) {
            input_.Hide();
            if (!ended_) {
                visit_->Finish(t, true);
                ended_ = t;
            }
            visible_.reset();
        }
        if (!ended_) {
            visit_->Advance(t);
            if (Held() && !visit_->Held()) input_.Hide();
            if (visit_->mode == Mode::DoneAuto || visit_->mode == Mode::Done || visit_->mode == Mode::Gone)
                ended_ = t;
        }
        if (!available || (ended_ && t - *ended_ >= .35)) {
            input_.Hide();
            visible_.reset();
            visit_.reset();
            return asleep_;
        }
        return false;
    }
    std::optional<Scene> Render(Clock::time_point now, cat::Pose& pose, bool longhair, POINT origin, LONG padding,
                                float scale) {
        if (!visit_)
            return {};
        const double t = Time(now);
        auto scene = visit_->Frame(longhair);
        const double weight = Ease(t, 0, .35) * (ended_ ? 1 - Ease(t - *ended_, 0, .35) : 1);
        Blend(pose, scene, weight);
        if (ended_) {
            scene.alpha *= weight;
            return scene;
        }
        longhair_ = longhair;
        visible_ = scene;
        if (visit_->Available() || Held()) {
            const auto& b = scene.box;
            if (scale != scale_ && Held())
                input_.End(true);
            scale_ = scale;
            auto px = [scale](double x) { return std::lround(x * scale); };
            LONG y = origin.y + padding;
            input_.Place({origin.x + px(b.x - 54 - b.extra), y + px(35.6 - 16.3 * b.flap + b.y),
                          origin.x + px(b.x + 54), y + px(73 + b.y)});
        } else
            input_.Hide();
        return scene;
    }
};
} // namespace cardboard
