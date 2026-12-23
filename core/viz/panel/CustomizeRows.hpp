#pragma once
#include <string>
#include <string_view>

#include "viz/panel/CustomizeControls.hpp"
#include "viz/params/Params.hpp"

// What each Customize control draws as, on this look and this style: the widget, the scene param it writes,
// the words on it, its value, range, default, unit and steps, and whether it draws at all. Pure: no GL, no JNI.
//
// WHY native (owner 2026-11-12): which widget a control is, which words it shows and when it hides
// (Catch pull with no catch points, Liquid's sliders with Liquid off, Fluid's glow sliders with its glow off)
// are decisions about the engine's params, so they sit beside the map that files the controls
// (CustomizeMap) and the shell only draws the rows this hands it. Host-tested in core/tests/customize_rows_test.cpp.
namespace geode::viz::customize {

// Bumped whenever a row type or field changes meaning.
constexpr int kRowsVersion = 2;

// The shell's state a row reads besides the look.
struct RowContext {
    std::string styleId;     // "" for any style
    std::string query;       // the panel's search text; blank shows everything
    bool transition = false;  // a style transition is chosen
    int liquidMode = 0;       // the renderer's Liquid mode: 0 off, 1 full
};

// The rows for keys (one control key a line, a section's order), skipping what does not draw here.
// Rows, '|'-separated, one per line, after a header:
//   rows|<kRowsVersion>
//   SLIDER|<key>|<field>|<label>|<value>|<min>|<max>|<default, empty for none>|<unit or -1>|<steps>
//   INT|<key>|<field>|<label>|<value>|<min>|<max>
//   CHECK|<key>|<field>|<label>|<0 or 1>
//   CHIPS|<key>|<field>|<label>|<selected>|<choice>|<choice>...
//   PICK|<key>|<field>|<label>|<selected>|<choice>|<choice>...
//   HINT|<key>|<word>                       a tip where a control would be (shown with Show tips)
//   NOTE|<key>|<text>                       a warning under the row above it
//   SHELL|<key>|<source>|<word>|<min>|<max>|<unit or -1>    a slider over a value the shell holds:
//                                           source ATTACK, DECAY or TRANSITION
//   PIECE|<id>|<lock key>|<label>|<text>    a piece the shell draws by id; label names it to Pro and the
//                                           screen reader, text is its button's words. Each is a <word>,
//                                           but for the palette pieces, whose label is the control's key
// A <word> is viz/panel/PanelText's `ref`: "id:<id>" and what fills it, for the shell to resolve to its own
// string; "" for none. @personality is in the rows under any search: the shell matches a search to its words.
// Numbers in util/TableNumber's form.
std::string rows(std::string_view keys, const SceneParams& p, const RowContext& context);

// Whether text matches the panel's search: blank matches, else a case-blind part of it.
bool matches(std::string_view query, std::string_view text);

// Whether the panel's search has nothing in it (only spaces and tabs): the whole panel shows.
bool blank(std::string_view query);

}  // namespace geode::viz::customize
