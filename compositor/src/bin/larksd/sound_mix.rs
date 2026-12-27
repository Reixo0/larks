//! Android's "Audio adjustment": both channels as one, and how loud the left
//! and the right are beside each other. The sound worker puts it on every
//! role's stream to the output, so it holds for every speaker and headphone.

use std::process::Command;
use std::sync::{Mutex, PoisonError};

use serde_json::{Map, Value};
use tracing::warn;

#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct Mix {
    mono: bool,
    /// From -1, only the left, to 1, only the right.
    balance: f64,
}

pub(crate) const PLAIN: Mix = Mix {
    mono: false,
    balance: 0.0,
};

static MIX: Mutex<Mix> = Mutex::new(PLAIN);

impl Mix {
    fn of(document: &Map<String, Value>) -> Self {
        let find = |key: &str| document.get("accessibility").and_then(|of| of.get(key));
        Self {
            mono: find("monoAudio").and_then(Value::as_bool) == Some(true),
            balance: find("audioBalance")
                .and_then(Value::as_f64)
                .map_or(0.0, |balance| balance.clamp(-1.0, 1.0)),
        }
    }

    /// How much of the left and the right the left plays, then the right.
    fn gains(self) -> [[f64; 2]; 2] {
        // audio_utils' Balance: the side turned down follows x(x + 0.2).
        let curve = |x: f64| x * (x + 0.2) / 1.2;
        let left = curve(1.0 - self.balance.max(0.0));
        let right = curve(1.0 + self.balance.min(0.0));
        if self.mono {
            [[left / 2.0; 2], [right / 2.0; 2]]
        } else {
            [[left, 0.0], [0.0, right]]
        }
    }

    /// The filter PipeWire's converter runs for it; empty for none.
    fn filter(self) -> String {
        if self == PLAIN {
            return String::new();
        }
        let [left, right] = self.gains();
        let mixer = |name: &str, [first, second]: [f64; 2]| {
            format!(
                "{{ type=builtin name={name} label=mixer \
                 control={{ \\\"Gain 1\\\"={first:.4} \\\"Gain 2\\\"={second:.4} }} }}"
            )
        };
        let link = |from: &str, to: &str| {
            format!("{{ output=\\\"{from}:Out\\\" input=\\\"{to}\\\" }}")
        };
        format!(
            "{{ nodes = [ {} {} {{ type=builtin name=cl label=copy }} \
             {{ type=builtin name=cr label=copy }} ] links = [ {} {} {} {} ] \
             inputs=[ \\\"cl:In\\\" \\\"cr:In\\\" ] outputs=[ \\\"l:Out\\\" \\\"r:Out\\\" ] }}",
            mixer("l", left),
            mixer("r", right),
            link("cl", "l:In 1"),
            link("cr", "l:In 2"),
            link("cl", "r:In 1"),
            link("cr", "r:In 2"),
        )
    }
}

pub(crate) fn follow(document: &Map<String, Value>) {
    let mix = Mix::of(document);
    let before = std::mem::replace(
        &mut *MIX.lock().unwrap_or_else(PoisonError::into_inner),
        mix,
    );
    if before != mix {
        crate::system_controls::mix_changed();
    }
}

pub(crate) fn mix() -> Mix {
    *MIX.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Gives the PipeWire node `node` the mix; false when it did not take it.
pub(crate) fn give(node: u32, mix: Mix) -> bool {
    let properties = format!(
        "{{ params = [ \"audioconvert.filter-graph.0\" \"{}\" ] }}",
        mix.filter()
    );
    match Command::new("timeout")
        .args(["2", "pw-cli", "set-param", &node.to_string(), "Props", &properties])
        .output()
    {
        Ok(output) if output.status.success() => true,
        Ok(output) => {
            warn!(node, status = %output.status, "PipeWire did not take the audio adjustment");
            false
        }
        Err(error) => {
            warn!(%error, "could not run pw-cli for the audio adjustment");
            false
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mix(document: Value) -> Mix {
        Mix::of(document.as_object().expect("an object"))
    }

    #[test]
    fn without_a_choice_the_sound_stays_as_it_is() {
        assert_eq!(mix(serde_json::json!({})), PLAIN);
        assert_eq!(PLAIN.filter(), "");
        assert_eq!(PLAIN.gains(), [[1.0, 0.0], [0.0, 1.0]]);
    }

    #[test]
    fn balance_turns_one_side_down_as_android_does() {
        let of = |balance: f64| {
            mix(serde_json::json!({"accessibility": {"audioBalance": balance}})).gains()
        };
        assert_eq!(of(1.0), [[0.0, 0.0], [0.0, 1.0]]);
        assert_eq!(of(-7.0), [[1.0, 0.0], [0.0, 0.0]]);
        let [[left, _], [_, right]] = of(0.5);
        assert!((left - 0.35 / 1.2).abs() < 1e-9);
        assert!((right - 1.0).abs() < 1e-9);
    }

    #[test]
    fn mono_plays_half_of_each_on_both() {
        let mono = mix(serde_json::json!({"accessibility": {"monoAudio": true}}));
        assert_eq!(mono.gains(), [[0.5, 0.5], [0.5, 0.5]]);
        let filter = mono.filter();
        assert!(filter.contains("\\\"Gain 2\\\"=0.5000"));
        assert_eq!(filter.matches('{').count(), filter.matches('}').count());
    }
}
