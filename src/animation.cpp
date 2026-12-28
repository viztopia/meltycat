#include "animation.h"

#include <algorithm>
#include <cmath>

namespace cat {
namespace {

using namespace std::chrono_literals;

constexpr auto idleDuration = 6s;
constexpr auto firstLightDuration = 30s;
constexpr auto inputTwitchInterval = 3s;
constexpr float stirDuration = 0.5f;
constexpr auto inputPairWindow = 700ms;
constexpr auto returnStill = 1500ms;
constexpr float guestBraceTime = 0.19f;
constexpr float mouseWakeDistance = 20.0f;
constexpr float huntSpeed = 1450.0f;
constexpr float huntMotionTime = 0.115f;
constexpr float sustainHuntSpeed = 700.0f;
constexpr float sustainHuntMotionTime = 0.085f;
constexpr auto huntHold = 1250ms;
constexpr auto huntMotionGap = 240ms;
constexpr float levelTwoDelay = 2.0f;
constexpr float levelThreeDelay = 3.5f;
constexpr auto levelTwoHold = 2s;
constexpr auto levelTwoResumeGrace = 120ms;
constexpr float huntRelease = 0.55f;
constexpr float braceReleaseSpeed = 0.7f;
constexpr float chatterLetterPause = 0.13f;
constexpr float chatterWordPause = 0.62f;
constexpr float pi = 3.14159265f;
constexpr float tailFadeStarts = 5.0f;
constexpr float tailStops = 12.5f;
constexpr float earTwitchDuration = 0.15f;
constexpr float earTwitchSpacing = 0.22f;
constexpr float maxPetSpeed = 460.0f;
constexpr float petStep = 2.5f;
constexpr float minPetTravel = 8.0f;
constexpr auto petOnset = 3s;
constexpr auto petMotionGap = 400ms;
constexpr auto petSlipGrace = 350ms;
constexpr float petSquintClose = 0.28f;
constexpr float petSquintOpen = 1.0f;
constexpr float pawTuckDuration = 0.7f;
constexpr float pawUntuckDuration = 0.25f;
constexpr float waveCycleDuration = 1.1f;
constexpr float waveFadeDuration = 1.4f;

constexpr std::string_view chatterWords[]{"food", "chicken", "salmon", "fish"};
constexpr std::string_view morseLetters[]{
    ".-", "-...", "-.-.", "-..", ".", "..-.", "--.", "....", "..", ".---", "-.-", ".-..", "--",
    "-.", "---", ".--.", "--.-", ".-.", "...", "-", "..-", "...-", ".--", "-..-", "-.--", "--..",
};

constexpr float yawnDelay = 1.0f;
constexpr float yawnDuration = 3.6f;

float Smooth01(float t) {
    const float u = std::clamp(t, 0.0f, 1.0f);
    return u * u * (3 - 2 * u);
}

struct Key {
    float time, value;
};

float Keyed(float t, std::initializer_list<Key> keys) {
    auto previous = *keys.begin();
    for (const auto& key : keys) {
        if (t < key.time) {
            if (t <= previous.time) return previous.value;
            const float u = Smooth01((t - previous.time) / (key.time - previous.time));
            return previous.value + (key.value - previous.value) * u;
        }
        previous = key;
    }
    return previous.value;
}

float Lids(float t) {
    if (t <= 0 || t >= 1) return 0;
    return t < 0.23f ? Smooth01(t / 0.23f) : t < 0.38f ? 1 : 1 - Smooth01((t - 0.38f) / 0.62f);
}

float Approach(float value, float target, float step) {
    return value + std::clamp(target - value, -step, step);
}

} // namespace

void Animation::AttendGuest(Gdiplus::PointF target, GuestHuntLevel level) {
    guestRequest_ = GuestRequest{GuestMode::Attend, target, level};
}

void Animation::DozeForGuest(bool peek, std::optional<Gdiplus::PointF> target) {
    guestRequest_ = GuestRequest{peek ? GuestMode::Peek : GuestMode::Doze, target.value_or(Gdiplus::PointF{}),
                                 GuestHuntLevel::LevelZero, peek && target.has_value()};
}

void Animation::ReleaseGuest() {
    guestRequest_.reset();
    followingPlayer_ = false;
}

void Animation::BeginSleep(Clock::time_point now) {
    sleepStarted_ = now;
    nextDream_ = tailStops + std::uniform_real_distribution<float>(5, 8)(random_);
    dreamCount_ = 0;
    nextEarTwitch_ = nextDream_ + earTwitchInterval_(random_);
    earTwitchCount_ = 0;
    // Forty percent keep both paws out. The remaining naps split evenly between the three tucks.
    const int roll = pawTuckRoll_(random_);
    pawTuckAt_ = pawTuckDelay_(random_);
    tuckLeft_ = (roll >= 4 && roll < 6) || roll >= 8;
    tuckRight_ = roll >= 6;
}

void Animation::ObserveHunt(Clock::time_point now, float elapsed, Gdiplus::PointF delta, float distance) {
    const auto gap = now - lastHuntMotion_;
    if (gap > huntMotionGap) {
        stageMotionTime_ = 0;
        if (huntStage_ == HuntStage::LevelThree) huntStage_ = HuntStage::LevelTwo;
    }
    if (huntStage_ == HuntStage::LevelTwo && gap >= levelTwoHold &&
        now - lastLevelTwoFastSample_ > levelTwoResumeGrace) {
        huntStage_ = HuntStage::Ordinary;
        fastMotionTime_ = 0;
        fastTravel_ = 0;
        fastDisplacement_ = {};
    }
    if (huntStage_ == HuntStage::LevelOne && gap >= huntHold) huntStage_ = HuntStage::Ordinary;

    const float recent = std::exp(-elapsed / 0.22f);
    fastMotionTime_ *= recent;
    fastTravel_ *= recent;
    fastDisplacement_.X *= recent;
    fastDisplacement_.Y *= recent;

    // Once the cat is hunting, ordinary changes of pace within a shake can sustain it.
    const bool hunting = huntStage_ != HuntStage::Ordinary;
    const float speed = hunting ? sustainHuntSpeed : huntSpeed;
    if (elapsed <= 0 || elapsed > 0.08f || distance < speed * elapsed) return;

    // Give a shake that started just before the hold expired time to reverse direction.
    if (huntStage_ == HuntStage::LevelTwo && gap < levelTwoHold) lastLevelTwoFastSample_ = now;

    // A quick sweep in one direction has nearly the same travel and displacement.
    const float weight = std::min(1.0f, 4200.0f * elapsed / distance);
    fastTravel_ += distance * weight;
    fastDisplacement_.X += delta.X * weight;
    fastDisplacement_.Y += delta.Y * weight;
    fastMotionTime_ += std::min(elapsed, 0.036f);
    const float motionTime = hunting ? sustainHuntMotionTime : huntMotionTime;
    const float displacementRatio = hunting ? 0.86f : 0.72f;
    if (fastMotionTime_ >= motionTime &&
        std::hypot(fastDisplacement_.X, fastDisplacement_.Y) < displacementRatio * fastTravel_) {
        if (huntStage_ == HuntStage::Ordinary) {
            huntStage_ = HuntStage::LevelOne;
        } else if (huntStage_ != HuntStage::LevelThree) {
            // Tolerate brief reversals, but only count samples that meet the hunt conditions.
            stageMotionTime_ += elapsed;
            const bool levelOne = huntStage_ == HuntStage::LevelOne;
            if (stageMotionTime_ >= (levelOne ? levelTwoDelay : levelThreeDelay)) {
                huntStage_ = levelOne ? HuntStage::LevelTwo : HuntStage::LevelThree;
                stageMotionTime_ = 0;
            }
        }
        lastHuntMotion_ = now;
    }
}

void Animation::ObservePetting(Clock::time_point now, POINT cursor, float scale, float elapsed, float distance,
                               bool overCat) {
    const bool eligible = overCat && elapsed > 0 && elapsed <= 0.15f && distance <= maxPetSpeed * elapsed;
    if (eligible) lastPetEligible_ = now;
    // A stroke in progress forgives a brief slip off the head or a short pause.
    const bool slipped = !eligible && (!petStarted_ || now - lastPetEligible_ > petSlipGrace);
    const auto motionGap = petStarted_ ? petMotionGap + petSlipGrace : petMotionGap;
    if (slipped || (petStarted_ && now - lastPetMotion_ > motionGap)) {
        petStarted_.reset();
        petting_ = false;
    }
    if (!eligible || distance == 0) return;

    if (!petStarted_) {
        petStarted_ = lastPetMotion_ = now;
        petAnchor_ = cursor;
        petTravel_ = 0;
        return;
    }
    // Measure from the last accepted position so single-pixel tremors cannot sustain a stroke.
    const float step = std::hypot((cursor.x - petAnchor_.x) / scale, (cursor.y - petAnchor_.y) / scale);
    if (step < petStep) return;
    lastPetMotion_ = now;
    petAnchor_ = cursor;
    if (!petting_) {
        petTravel_ += step;
        if (petTravel_ < minPetTravel || now - *petStarted_ < petOnset) return;
        petting_ = true;
        nextPetIsNote_ = false;
        nextPetSymbol_ = now + std::chrono::milliseconds(firstPetSymbolDelayMs_(random_));
        return;
    }
    if (now < nextPetSymbol_) return;
    petSymbolsStarted_ = now;
    petIsNote_ = nextPetIsNote_ && !DeepAsleep();
    petSymbolCount_ = petIsNote_ ? 1 : petHeartSize_(random_);
    nextPetIsNote_ = pickPetNote_(random_);
    const auto interval = std::chrono::milliseconds(petSymbolIntervalMs_(random_));
    nextPetSymbol_ = now + interval + (longPetPause_(random_) ? 4s : 0s);
}

void Animation::ObserveLife(Clock::time_point now, bool activity, bool wakingInput, bool windowChanged,
                            bool huntStarted, bool music) {
    const bool musicStarted = music && !music_;
    const bool musicEnded = music_ && !music;
    if (musicEnded && life_ == LifeState::Light) phaseEnds_ = now + firstLightDuration;
    music_ = music;
    interruption_ = Interruption::None;
    if (huntStarted || musicStarted) {
        if (AsleepFromInput() || sleepGame_)
            interruption_ = huntStarted ? Interruption::Hunt : Interruption::Music;
        life_ = LifeState::Awake;
        lastActivity_ = now;
        stirredAt_.reset();
        return;
    }

    if (life_ == LifeState::Awake) {
        if (!lastActivity_) lastActivity_ = now;
        if (now - *lastActivity_ >= idleDuration && !wakeAge_) {
            life_ = LifeState::Light;
            sleptDeeply_ = owesYawn_ = false;
            phaseEnds_ = (musicEnded ? now : *lastActivity_ + idleDuration) + firstLightDuration;
        } else if (activity) {
            lastActivity_ = now;
        }
    }
    // A stalled frame can cross more than one boundary. Draw each duration once.
    while (!music_ && life_ != LifeState::Awake && now >= phaseEnds_) {
        const auto boundary = phaseEnds_;
        if (life_ == LifeState::Light) {
            life_ = LifeState::Deep;
            sleptDeeply_ = true;
            phaseEnds_ += std::chrono::seconds(deepSeconds_(random_));
            inputTwitchAt_.reset();
            stirredAt_.reset();
        } else {
            life_ = LifeState::Light;
            phaseEnds_ += std::chrono::seconds(lightSeconds_(random_));
            stirredAt_ = boundary;
        }
    }
    if (life_ == LifeState::Light && wakingInput) {
        life_ = LifeState::Awake;
        lastActivity_ = now;
        stirredAt_.reset();
    } else if (life_ == LifeState::Deep && (wakingInput || windowChanged) && !petting_ &&
               (!inputTwitchAt_ || now - *inputTwitchAt_ >= inputTwitchInterval)) {
        inputTwitchAt_ = now;
        inputTwitchSide_ = twitchRightEar_(random_) ? 1.0f : -1.0f;
    }
}

void Animation::Observe(Clock::time_point now, POINT cursor, std::optional<DWORD> inputTick, float scale,
                        bool overCat, bool windowChanged, bool sleepGame, bool music, bool guestHoldsCursor) {
    sleepGame_ = sleepGame;
    if (lastObservation_) {
        const float elapsed = std::chrono::duration<float>(now - *lastObservation_).count();
        const Gdiplus::PointF delta{(cursor.x - previousCursor_.x) / scale, (cursor.y - previousCursor_.y) / scale};
        const float distance = std::hypot(delta.X, delta.Y);
        if (distance > 0) lastCursorMotion_ = now;
        mouseTravel_ = mouseTravel_ * std::exp(-elapsed / 0.38f) + distance;
        ObservePetting(now, cursor, scale, elapsed, distance, overCat && !sleepGame_ && !guestHoldsCursor);
        const auto previousHunt = huntStage_;
        if (petting_ || guestHoldsCursor) {
            huntStage_ = HuntStage::Ordinary;
            fastMotionTime_ = 0;
            fastTravel_ = 0;
            fastDisplacement_ = {};
            stageMotionTime_ = 0;
        } else {
            ObserveHunt(now, elapsed, delta, distance);
        }

        // Session input includes mouse, buttons, wheel and keyboard without exposing keys.
        const bool newInput = inputTick && previousInputTick_ && *inputTick != *previousInputTick_;
        const bool stationaryInput = newInput && distance == 0;
        const bool inputBurst = stationaryInput && stationaryInputAt_ &&
                                now - *stationaryInputAt_ <= inputPairWindow;
        if (stationaryInput) stationaryInputAt_ = now;

        const bool mouseBurst = distance > 0 && mouseTravel_ >= mouseWakeDistance;
        ObserveLife(now, petting_ || newInput || distance > 0, petting_ || mouseBurst || inputBurst, windowChanged,
                    previousHunt == HuntStage::Ordinary && huntStage_ != HuntStage::Ordinary, music);
    } else {
        lastActivity_ = now;
        music_ = music;
        BeginSleep(now);
    }
    previousCursor_ = cursor;
    if (inputTick) previousInputTick_ = inputTick;
    lastObservation_ = now;
}

std::string_view Animation::AdvanceChatter(float dt) {
    const auto word = chatterWords[chatterWord_];
    const auto code = morseLetters[word[chatterLetter_] - 'a'];
    const bool lastLetter = chatterLetter_ + 1 == word.size();
    const float visibleTime = chatterMarkLifetime + chatterMarkStagger * static_cast<float>(code.size() - 1);
    const float letterTime = visibleTime + (lastLetter ? chatterWordPause : chatterLetterPause);
    chatterAge_ += dt;
    if (chatterAge_ < visibleTime) return code;
    if (chatterAge_ < letterTime) return {};

    chatterAge_ -= letterTime;
    if (lastLetter) {
        chatterLetter_ = 0;
        if (chatterWord_ == 0 && ++foodRepeats_ == 3) {
            chatterWord_ = chatterAlternate_(random_);
            foodRepeats_ = 0;
        } else {
            chatterWord_ = 0;
        }
    } else {
        ++chatterLetter_;
    }
    return morseLetters[chatterWords[chatterWord_][chatterLetter_] - 'a'];
}

Pose Animation::Sample(Clock::time_point now, Gdiplus::PointF cursor, float tailDirection, bool newPerch,
                       music::Motion groove, HuntTail huntTail, bool holdsStill) {
    const auto elapsed = lastFrame_ ? now - *lastFrame_ : Clock::duration::zero();
    const float dt = std::min(std::chrono::duration<float>(elapsed).count(), 0.08f);
    lastFrame_ = now;

    const bool playerHunting = huntStage_ != HuntStage::Ordinary;
    if (guestRequest_ && playerHunting) {
        followingPlayer_ = true;
    } else if (followingPlayer_ && !petting_ && hunt_ == 0.0f &&
               (!lastCursorMotion_ || now - *lastCursorMotion_ >= returnStill)) {
        followingPlayer_ = false;
    }
    const bool guestHasCat = guestRequest_ && (!petting_ || sleepGame_) && !playerHunting && !followingPlayer_;
    attentionOnGuest_ = guestHasCat && guestRequest_->mode == GuestMode::Attend;
    const bool dozing = guestHasCat && guestRequest_->mode != GuestMode::Attend;
    // A peek freezes the sleeping pose after the player's pose has settled.
    const bool restingDoze = dozing && alert_ == 0.0f && hunt_ == 0.0f && brace_ == 0.0f && chatter_ == 0.0f;
    const bool peeking = restingDoze && guestRequest_->mode == GuestMode::Peek;
    const bool stillDuringPeek = restingDoze && (peeking || peek_ > 0);
    const float poseDt = stillDuringPeek ? 0.0f : dt;
    const bool guestBracing = attentionOnGuest_ && guestRequest_->level == GuestHuntLevel::LevelTwo;
    const auto target = attentionOnGuest_ ? guestRequest_->target : cursor;

    const bool realAwake = !AsleepFromInput();
    const bool awake = !dozing && (realAwake || guestRequest_.has_value());
    const bool naturalDeep = !awake && !dozing && DeepAsleep();
    // Guest doze and the visible deep nap have their own drawing clocks.
    if (naturalDeep && !presentedNaturalDeep_) {
        BeginSleep(now);
        nextDream_ = 0;
        nextEarTwitch_ = earTwitchInterval_(random_);
    } else if (dozing && !presentedDozing_) {
        BeginSleep(now);
    } else if (!awake && presentedAwake_ && !naturalDeep && !dozing) {
        // Start the visible light nap without rolling new dreams or paw positions.
        sleepStarted_ = now;
    }
    // Whenever a guest puts the cat to sleep, or stops keeping it up, the nap starts afresh.
    if (presentedAwake_ && !awake && (dozing || guestKeptAwake_)) sleptDeeply_ = false;
    guestKeptAwake_ = awake && !realAwake;
    presentedNaturalDeep_ = naturalDeep;
    presentedDozing_ = dozing;
    if (stillDuringPeek) sleepStarted_ += std::min(elapsed, now - sleepStarted_);
    const bool hunting = attentionOnGuest_ ? guestRequest_->level != GuestHuntLevel::LevelZero : awake && playerHunting;
    const bool chattering = awake && huntStage_ == HuntStage::LevelThree;
    const bool bracing = guestBracing || chattering || (awake && huntStage_ == HuntStage::LevelTwo);

    if (newPerch) {
        gaze_ = target;
        wakeAge_.reset();
        squint_ = 0;
        petSymbolCount_ = 0;
        if (!awake) alert_ = 0;
        if (!hunting) hunt_ = 0;
        if (!bracing) brace_ = 0;
        if (!chattering) chatter_ = 0;
    }
    const float follow = 1.0f - std::exp(-19.0f * poseDt);
    gaze_.X += (target.X - gaze_.X) * follow;
    gaze_.Y += (target.Y - gaze_.Y) * follow;

    if (awake && !presentedAwake_ && !newPerch && sleptDeeply_ && (holdsStill || hunting))
        owesYawn_ = true;
    if (guestRequest_ || petting_ || music_ || !awake || newPerch) owesYawn_ = false;
    if (owesYawn_ && !holdsStill && !hunting && hunt_ == 0 && alert_ == 1 && !wakeAge_) {
        owesYawn_ = false;
        wakeAge_ = yawnDelay - 0.4f;
        wokeFrom_ = 1;
        blinksAwake_ = false;
        nextBlink_ = std::max(nextBlink_, animationTime_ + 3);
        yawning_ = 1;
    }
    if (awake && !presentedAwake_ && !newPerch && !holdsStill && alert_ < 0.5f) {
        wakeAge_ = 0.0f;
        wokeFrom_ = alert_;
        blinksAwake_ = pickWakeBlink_(random_);
        nextBlink_ = animationTime_ + blinkInterval_(random_);
        yawning_ = sleptDeeply_ && !guestRequest_ && !hunting && !petting_ && !music_ ? 1.0f : 0.0f;
    }
    presentedAwake_ = awake;
    if (!awake || holdsStill) wakeAge_.reset();
    if (wakeAge_) {
        const float age = *wakeAge_;
        *wakeAge_ += dt;
        alert_ = wokeFrom_ + (1 - wokeFrom_) * Smooth01(*wakeAge_ / (hunting ? 0.2f : 0.36f));
        if (age > yawnDelay + yawnDuration) wakeAge_.reset();
    } else if (!dozing || brace_ == 0.0f) {
        // Put the braced body down before letting the head and eyes settle into the nap.
        alert_ = Approach(alert_, awake ? 1.0f : 0.0f, poseDt / (awake ? 0.24f : 0.48f));
    }
    const float previousHunt = hunt_;
    const float release = brace_ > 0 ? huntRelease / braceReleaseSpeed : huntRelease;
    hunt_ = awake || dozing
        ? Approach(hunt_, hunting ? 1.0f : 0.0f, poseDt / (hunting ? 0.18f : release))
        : 0.0f;
    const float hunt = hunt_ * hunt_ * (3.0f - 2.0f * hunt_);
    if (bracing) {
        brace_ = Approach(brace_, 1.0f, poseDt / (guestBracing ? guestBraceTime : 1.25f));
        if (guestBracing && brace_ > 0.999999f) brace_ = 1.0f;
    } else if (!hunting && previousHunt > 0) {
        // A partly raised body relaxes over the same interval as the pupils.
        brace_ *= hunt_ / previousHunt;
    } else {
        brace_ = Approach(brace_, 0.0f, poseDt / release);
    }
    peek_ = Approach(peek_, peeking ? 1.0f : 0.0f, dt / (peeking ? 0.25f : 0.7f));
    catLooking_ = alert_ > 0.05f || peek_ > 0.05f;
    bracedAtGuest_ = guestBracing && brace_ == 1.0f;
    const float brace = brace_ * brace_ * (3.0f - 2.0f * brace_);
    const bool gentle = huntTail == HuntTail::Gentle;
    const float tipRate = gentle ? 15.0f : 34.0f;
    const float tipAmplitude = gentle ? 0.36f : 0.62f;
    tailTipPhase_ = brace > 0 ? std::fmod(tailTipPhase_ + poseDt * (5.0f + tipRate * brace), 2.0f * pi) : 0.0f;
    const float tailTwitch = tipAmplitude * brace * (0.45f + 0.55f * brace) * std::sin(tailTipPhase_);

    chatter_ = Approach(chatter_, chattering ? 1.0f : 0.0f, poseDt / (chattering ? 0.16f : 0.23f));
    std::string_view chatterCode;
    if (chattering) {
        chatterCode = AdvanceChatter(dt);
    } else {
        chatterAge_ = 0;
        chatterWord_ = 0;
        chatterLetter_ = 0;
        foodRepeats_ = 0;
    }

    float dreamAge = 0;
    int visibleDreams = 0;
    float earTwitch = 0;
    bool tuckPaws = false;
    if (awake) {
        tailMotion_ = Approach(tailMotion_, 1.0f, dt / 0.35f);
    } else if (!stillDuringPeek) {
        // This also controls the longhair tail's curvature. Ease through sleep
        // boundaries instead of snapping the whole plume to a new angle.
        const float age = std::chrono::duration<float>(now - sleepStarted_).count();
        const float settle = Smooth01((age - tailFadeStarts) / (tailStops - tailFadeStarts));
        const float rest = dozing ? 0.f : .5f;
        const float targetMotion = naturalDeep ? 0.f : 1 - (1 - rest) * settle;
        tailMotion_ = Approach(tailMotion_, targetMotion, dt / (targetMotion > tailMotion_ ? 1.f : 4.f));
    }
    if (!stillDuringPeek && (dozing || naturalDeep)) {
        const float sleepAge = std::chrono::duration<float>(now - sleepStarted_).count();
        tuckPaws = sleepAge >= pawTuckAt_;
        if (sleepAge >= nextDream_) {
            dreamStarted_ = nextDream_;
            dreamCount_ = dreamSize_(random_);
            nextDream_ = sleepAge + dreamInterval_(random_);
        }
        dreamAge = sleepAge - dreamStarted_;
        if (dreamCount_ > 0 && dreamAge < dreamLifetime + (dreamCount_ - 1) * dreamStagger) {
            visibleDreams = dreamCount_;
        }
        if (sleepAge >= nextEarTwitch_) {
            earTwitchStarted_ = nextEarTwitch_;
            nextEarTwitch_ = sleepAge + earTwitchInterval_(random_);
            earTwitchCount_ = earTwitchSize_(random_);
            earTwitchSide_ = twitchRightEar_(random_) ? 1.0f : -1.0f;
        }
        const float twitchAge = sleepAge - earTwitchStarted_;
        if (earTwitchCount_ > 0 && twitchAge < earTwitchCount_ * earTwitchSpacing) {
            const float phase = std::fmod(twitchAge, earTwitchSpacing) / earTwitchDuration;
            if (phase < 1.0f) earTwitch = earTwitchSide_ * std::sin(pi * phase);
        }
        if (naturalDeep && inputTwitchAt_) {
            const float phase = std::chrono::duration<float>(now - *inputTwitchAt_).count() / earTwitchDuration;
            if (phase < 1.0f) earTwitch = inputTwitchSide_ * std::sin(pi * phase);
        }
    }

    const float tuckStep = poseDt / (tuckPaws ? pawTuckDuration : pawUntuckDuration);
    pawTuckLeft_ = dozing ? 0.0f : Approach(pawTuckLeft_, tuckPaws && tuckLeft_ ? 1.0f : 0.0f, tuckStep);
    pawTuckRight_ = dozing ? 0.0f : Approach(pawTuckRight_, tuckPaws && tuckRight_ ? 1.0f : 0.0f, tuckStep);
    const auto smooth = [](float v) { return v * v * (3.0f - 2.0f * v); };

    const float previousTime = animationTime_;
    if (tailMotion_ > 0) animationTime_ += poseDt;
    const float t = animationTime_;
    constexpr float curlDuration = 2.2f;
    constexpr float blinkDuration = 0.16f;
    // Decide at the start of a curl. Closing the eyes should neither
    // unwind a moving tail nor let a new curl start during a nap.
    if (previousTime < nextCurl_ && t >= nextCurl_) curling_ = awake;
    if (t > nextCurl_ + curlDuration) {
        curling_ = false;
        nextCurl_ = t + curlInterval_(random_);
    }
    if (t > nextBlink_ + blinkDuration) nextBlink_ = t + blinkInterval_(random_);

    const float curlPhase = std::clamp((t - nextCurl_) / curlDuration, 0.0f, 1.0f);
    const float blinkPhase = std::clamp((t - nextBlink_) / blinkDuration, 0.0f, 1.0f);
    const float curl = curling_ ? std::sin(pi * curlPhase) : 0.f;
    // Now and then the tail ripples once or twice, instead of its usual swing and curl.
    if (awake && t >= nextTailPose_) {
        waveCycles_ = waveCycleCount_(random_);
        tailPoseStarted_ = t;
        nextTailPose_ = t + waveCycles_ * waveCycleDuration + waveFadeDuration + tailPoseInterval_(random_);
    }
    const float poseDuration = waveCycles_ * waveCycleDuration + waveFadeDuration;
    const float posePhase = (t - tailPoseStarted_) / poseDuration;
    float poseAmount = 0;
    if (posePhase > 0 && posePhase < 1) {
        const float edge = std::min(1.0f, std::min(posePhase / 0.18f, (1.0f - posePhase) / 0.4f));
        poseAmount = edge * edge * (3.0f - 2.0f * edge) * tailMotion_ * (1.0f - curl * curl);
    }
    float wavePhase = 6.2831853f * waveCycles_ * std::clamp(posePhase, 0.0f, 1.0f);
    if (!awake && !dozing && !naturalDeep && stirredAt_) {
        const float stir = std::chrono::duration<float>(now - *stirredAt_).count() / stirDuration;
        if (stir < 1.0f) {
            poseAmount = 0.65f * std::sin(pi * stir);
            wavePhase = 6.2831853f * stir;
            earTwitch = 0.75f * std::abs(std::sin(2.0f * pi * stir));
        }
    }
    const float swing = 0.53f * std::sin(1.84f * t) + 0.23f * std::sin(2.73f * t + 0.6f);
    const bool visiblePetting = petting_ && !sleepGame_;
    squint_ = Approach(squint_, visiblePetting ? 1.0f : 0.0f, poseDt / (visiblePetting ? petSquintClose : petSquintOpen));
    const float squint = squint_ * squint_ * (3.0f - 2.0f * squint_);
    float shut = std::sin(pi * blinkPhase);
    // Half the time, a blink to clear the sleep away.
    if (blinksAwake_ && wakeAge_) shut = std::max(shut, Lids((*wakeAge_ - 0.5f) / 0.3f));
    const float blink = shut * (1.0f - hunt) * (1.0f - squint);
    const float eyelid = std::max(alert_ * (1.0f - blink) * (1.0f - 0.93f * squint), 0.6f * smooth(peek_));
    float petSymbolAge = 0;
    if (petSymbolCount_ > 0) {
        petSymbolAge = std::chrono::duration<float>(now - petSymbolsStarted_).count();
        if (petSymbolAge >= petSymbolLifetime + (petSymbolCount_ - 1) * petSymbolStagger) petSymbolCount_ = 0;
    }
    // While the tail ripples, the ordinary swing eases down to half its reach.
    const auto peekTarget = peeking && guestRequest_->aimedPeek
        ? std::optional<Gdiplus::PointF>(guestRequest_->target) : std::nullopt;
    const bool playerHasCat = petting_ || playerHunting;
    const bool free = !playerHasCat && !attentionOnGuest_ && !dozing && peek_ == 0;
    grooveWeight_ = Approach(grooveWeight_, free ? 1.0f : 0.0f, dt / 0.25f);
    const float yielding = grooveWeight_ * (1.0f - hunt) * (1.0f - brace) * (1.0f - squint);
    Pose pose{gaze_, swing * (1.0f - 0.5f * poseAmount) * tailMotion_, curl * curl * tailMotion_, eyelid,
            tailDirection, alert_,
            tailMotion_, dreamAge, visibleDreams, hunt, brace, tailTwitch, chatter_,
            chatterCode.empty() ? -1.0f : chatterAge_, earTwitch, chatterCode, squint, petSymbolAge,
            sleepGame_ ? 0 : petSymbolCount_,
            smooth(pawTuckLeft_), smooth(pawTuckRight_), poseAmount,
            wavePhase, petIsNote_, dozing && alert_ > 0, peekTarget,
            static_cast<float>(groove.nod * yielding), static_cast<float>(groove.tilt * yielding)};
    petPhase_ = squint > 0 ? std::fmod(petPhase_ + dt * 4.2f, 4 * pi) : 0;
    const float comfort = squint * (1 - hunt) * (1 - brace);
    pose.purr = comfort * (0.55f + 0.38f * std::sin(petPhase_) + 0.07f * std::sin(4 * petPhase_));
    pose.nuzzle = comfort * (0.68f + 0.32f * std::sin(0.5f * petPhase_ - 0.45f));
    if (!wakeAge_) return pose;

    const float lift = std::clamp((*wakeAge_ - 0.1f) / 0.5f, 0.0f, 1.0f);
    if (lift < 1) pose.headNudge.y -= 2.4f * std::sin(pi * lift) * (1 - brace);
    const float time = *wakeAge_ - yawnDelay;
    if (petting_ || hunting || guestRequest_)
        yawning_ = time <= 0 ? 0 : Approach(yawning_, 0, dt / 0.16f);
    if (yawning_ == 0 || time <= 0) return pose;
    pose.yawn = yawning_ * Keyed(time, {{0,0}, {.4f,.1f}, {1.5f,.96f}, {2.4f,1}, {3.15f,0}});
    const float opening = Keyed(time, {{.1f,1}, {.9f,0}, {2.9f,0}, {3.55f,1}});
    const float back = yawning_ * Keyed(time, {{0,0}, {1.5f,.8f}, {2.35f,1}, {3.1f,-.1f}, {3.55f,0}});
    const float strain = yawning_ * Keyed(time, {{1.2f,0}, {2,1}, {2.4f,1}, {2.75f,0}});
    const float phase = 6.2831853f * time;
    const float quiver = strain * (.7f * std::sin(11.3f * phase) + .3f * std::sin(8.1f * phase));
    pose.stretch = std::max(0.f, yawning_ * Keyed(time, {{.2f,0}, {1.5f,.75f}, {2.35f,1}, {3.2f,0}})
                                   + .05f * quiver);
    const float lids = 1 - yawning_ * (1 - opening);
    pose.eyeOpen = std::min(pose.eyeOpen, lids);
    pose.squint = std::max(pose.squint, 0.75f * (1 - lids));
    pose.headNudge.x += .3f * quiver;
    pose.headNudge.y -= 2.2f * back;
    pose.headNudge.angle += 6 * back + .9f * quiver;
    pose.cursor.Y -= 90 * std::max(0.f, back);
    return pose;
}

} // namespace cat
