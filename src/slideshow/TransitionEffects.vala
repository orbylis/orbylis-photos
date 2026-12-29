/*
* Copyright (c) 2010 Maxim Kartashev
*               2011-2013 Yorba Foundation
*
* This program is free software; you can redistribute it and/or
* modify it under the terms of the GNU Lesser General Public
* License as published by the Free Software Foundation; either
* version 2.1 of the License, or (at your option) any later version.
*
* This program is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
* General Public License for more details.
*
* You should have received a copy of the GNU General Public
* License along with this program; if not, write to the
* Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
* Boston, MA 02110-1301 USA
*/

public class TransitionEffectsManager {
    public const string NULL_EFFECT_ID = NullTransitionDescriptor.EFFECT_ID;
    public const string RANDOM_EFFECT_ID = RandomEffectDescriptor.EFFECT_ID;
    private static TransitionEffectsManager? instance = null;

    // effects are stored by effect ID
    private Gee.Map<string, Transitions.Descriptor> effects = new Gee.HashMap <
    string, Transitions.Descriptor > ();
    private Transitions.Descriptor null_descriptor = new NullTransitionDescriptor ();
    private Transitions.Descriptor random_descriptor = new RandomEffectDescriptor ();

    private TransitionEffectsManager () {
        Transitions.Descriptor[] all = {
            null_descriptor,
            random_descriptor,
            new FadeEffectDescriptor (),
            new SlideEffectDescriptor (),
            new CrumbleEffectDescriptor (),
            new BlindsEffectDescriptor (),
            new CircleEffectDescriptor (),
            new CirclesEffectDescriptor (),
            new ClockEffectDescriptor (),
            new SquaresEffectDescriptor (),
            new ChessEffectDescriptor (),
            new StripesEffectDescriptor ()
        };

        foreach (var desc in all) {
            effects.set (desc.get_id (), desc);
        }
    }

    public static void init () {
        instance = new TransitionEffectsManager ();
    }

    public static void terminate () {
        instance = null;
    }

    public static TransitionEffectsManager get_instance () {
        assert (instance != null);

        return instance;
    }

    public Gee.Collection<string> get_effect_ids () {
        return effects.keys;
    }

    public Gee.Collection<string> get_effect_names (owned CompareDataFunc<string>? comparator = null) {
        Gee.Collection<string> effect_names = new Gee.TreeSet<string> ((owned) comparator);
        foreach (Transitions.Descriptor desc in effects.values)
            effect_names.add (desc.get_name ());

        return effect_names;
    }

    public string? get_id_for_effect_name (string effect_name) {
        foreach (Transitions.Descriptor desc in effects.values) {
            if (desc.get_name () == effect_name)
                return desc.get_id ();
        }

        return null;
    }

    public Transitions.Descriptor? get_effect_descriptor (string effect_id) {
        return effects.get (effect_id);
    }

    public string get_effect_name (string effect_id) {
        Transitions.Descriptor? desc = get_effect_descriptor (effect_id);

        return (desc != null) ? desc.get_name () : _ ("(None)");
    }

    public Transitions.Descriptor get_null_descriptor () {
        return null_descriptor;
    }

    public TransitionClock? create_transition_clock (string effect_id) {
        Transitions.Descriptor? desc = get_effect_descriptor (effect_id);

        return (desc != null) ? new TransitionClock (desc) : null;
    }

    public TransitionClock create_null_transition_clock () {
        return new TransitionClock (null_descriptor);
    }
}

public class TransitionClock {
    // This method is called by TransitionClock to indicate that it's time for the transition to be
    // repainted.  The callback should call TransitionClock.paint () with the appropriate Drawable
    // either immediately or quite soon (in an expose event).
    public delegate void RepaintCallback ();

    private Transitions.Descriptor desc;
    private Transitions.Effect effect;
    private int desired_fps;
    private int min_fps;
    private int current_fps = 0;
    private OpTimer paint_timer;
    private Transitions.Visuals? visuals = null;
    private Transitions.Motion? motion = null;
    private unowned RepaintCallback? repaint = null;
    private uint timer_id = 0;
    private int64 time_started = 0;
    private int frame_number = 0;
    private bool cancelled = false;

    public TransitionClock (Transitions.Descriptor desc) {
        this.desc = desc;

        effect = desc.create ();
        effect.get_fps (out desired_fps, out min_fps);

        paint_timer = new OpTimer (desc.get_name ());
    }

    ~TransitionClock () {
        cancel_timer ();
        debug ("%s tick_msec=%d min/desired/current fps=%d/%d/%d", paint_timer.to_string (),
               (motion != null) ? motion.tick_msec : 0, min_fps, desired_fps, current_fps);
    }

    public bool is_in_progress () {
        return (!cancelled && motion != null) ? frame_number < motion.total_frames : false;
    }

    public void start (Transitions.Visuals visuals, Transitions.Direction direction,
                       int duration_msec, RepaintCallback repaint) {
        reset ();

        // if no desired FPS, this is a no-op transition
        if (desired_fps == 0)
            return;

        this.visuals = visuals;
        this.repaint = repaint;
        motion = new Transitions.Motion (direction, desired_fps, duration_msec);

        effect.start (visuals, motion);

        // start the timer
        // TODO: It may be smarter to not use Timeout naively, as it does not attempt to catch up
        // when tick () is called late.
        time_started = now_ms ();
        timer_id = Timeout.add_full (Priority.HIGH, motion.tick_msec, tick);
    }

    // This resets all state for the clock.  No check is done if the clock is running.
    private void reset () {
        visuals = null;
        motion = null;
        repaint = null;
        cancel_timer ();
        time_started = 0;
        frame_number = 1;
        current_fps = 0;
        cancelled = false;
    }

    private void cancel_timer () {
        if (timer_id != 0) {
            Source.remove (timer_id);
            timer_id = 0;
        }
    }

    // Calculate current FPS rate and returns true if it's above minimum
    private bool is_fps_ok () {
        assert (time_started > 0);

        if (frame_number <= 3)
            return true; // don't bother measuring if statistical data are too small

        double elapsed_msec = (double) (now_ms () - time_started);
        if (elapsed_msec <= 0.0)
            return true;

        current_fps = (int) ((frame_number * 1000.0) / elapsed_msec);
        if (current_fps < min_fps) {
            debug ("Transition rate of %dfps below minimum of %dfps (elapsed=%lf frames=%d)",
                   current_fps, min_fps, elapsed_msec, frame_number);
        }

        return (current_fps >= min_fps);
    }

    // Cancels current transition.
    public void cancel () {
        cancelled = true;
        cancel_timer ();
        effect.cancel ();

        // repaint to complete the transition
        repaint ();
    }

    // Call this whenever using a TransitionClock in the expose event.  Returns false if the
    // transition has completed, in which case the caller should paint the final result.
    public bool paint (Cairo.Context ctx, int width, int height) {
        if (!is_in_progress ())
            return false;

        paint_timer.start ();

        ctx.save ();

        if (effect.needs_clear_background ()) {
            ctx.set_source_rgba (visuals.bg_color.red, visuals.bg_color.green, visuals.bg_color.blue,
                                 visuals.bg_color.alpha);
            ctx.rectangle (0, 0, width, height);
            ctx.fill ();
        }

        effect.paint (visuals, motion, ctx, width, height, frame_number);

        ctx.restore ();

        paint_timer.stop ();

        return true;
    }

    private bool tick () {
        if (!is_fps_ok ()) {
            debug ("Cancelling transition: below minimum fps");
            cancel ();
        }

        // repaint always; this timer tick will go away when the frames have exhausted (and
        // guarantees the first frame is painted before advancing the counter)
        repaint ();

        if (!is_in_progress ()) {
            cancel_timer ();

            return false;
        }

        // advance to the next frame
        if (frame_number < motion.total_frames)
            effect.advance (visuals, motion, ++frame_number);

        return true;
    }
}

public class NullTransitionDescriptor : Transitions.Descriptor {
    public const string EFFECT_ID = "org.orbylis.photos.transitions.null";

    public override unowned string get_id () {
        return EFFECT_ID;
    }

    public override unowned string get_name () {
        return _ ("None");
    }

    public override Transitions.Effect create () {
        return new NullEffect ();
    }
}

public class NullEffect : Object, Transitions.Effect {
    public NullEffect () {
    }

    public void get_fps (out int desired_fps, out int min_fps) {
        desired_fps = 0;
        min_fps = 0;
    }

    public void start (Transitions.Visuals visuals, Transitions.Motion motion) {
    }

    public bool needs_clear_background () {
        return false;
    }

    public void paint (Transitions.Visuals visuals, Transitions.Motion motion, Cairo.Context ctx,
                       int width, int height, int frame_number) {
    }

    public void advance (Transitions.Visuals visuals, Transitions.Motion motion, int frame_number) {
    }

    public void cancel () {
    }
}
public class RandomEffectDescriptor : Transitions.Descriptor {
    public const string EFFECT_ID = "org.orbylis.photos.transitions.random";

    public override unowned string get_id () {
        return EFFECT_ID;
    }

    public override unowned string get_name () {
        return _ ("Random");
    }

    public override Transitions.Effect create () {
        return new NullEffect ();
    }
}
