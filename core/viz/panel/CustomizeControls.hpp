#pragma once
#include <string_view>
#include <vector>

// Every Customize control as data: its key, what it draws as, the scene param it writes and the words on it.
// Pure tables, so whatever names a control reads them here without the panel's rows (CustomizeRows): the rows
// themselves, and the "What it moves" pickers (viz/modulation/ModCatalog), which must call a control what
// Customize calls it.
namespace geode::viz::customize {

// What a control draws as.
enum class Widget {
    Slider,     // a float param
    IntSlider,  // a whole-number param, one tick per value
    Check,      // a switch
    Chips,      // a keepable pick from the param's choices
    Pick,       // a pick from the param's choices that no roll moves, so no kept mark
    Palette,    // Look's palette: the artwork button, then the stack or the palette list
    Geometry,   // Cymatics' plate: a pick, or a tip where the style holds it
    Liquid,     // Liquid's switch, with the hot-phone note under it
    Piece,      // a panel piece the shell draws with a composable of its own ("@id")
};

// When a control draws, beyond reaching the style.
enum class Rule {
    Always,
    CatchPoints,   // with at least one catch point
    DiveOrLiquid,  // with the endless zoom on, or Liquid on (Liquid dives on any style)
    Liquid,        // with Liquid on
    FluidStyle,    // on a look of the Fluid solver
    FluidGlow,     // with Fluid's glow on
    Sunrays,       // with Fluid's sunrays on
    Trails,        // with Trails on, where the style has the switch
    Tunnel,        // while the dive stage draws its tunnel: Endless zoom, Travel zoom, or Liquid on a 3D style
    Follow,        // while anything travels that Music follow shapes: Tunnel, or Liquid
    Drive,         // hidden on a style whose sound Audio drive cannot reach, unless a dive travels
    Unsearched,    // while the search box is empty: a whole page, no one row to match
    Transition,    // while a style transition is chosen
};

struct Control {
    const char* key;    // the Customize map's name: a ParamTable.inc meta label, or "@id"
    Widget widget;
    const char* field;  // the scene param it writes ("" for none)
    const char* label;  // the words on it; nullptr reads the key
    int unit;           // ParamUnit's wire (viz/panel/ParamText.hpp) to name, or -1 for the control's own
    Rule rule;
    bool noDefault;     // no Reset and no "Default" on the value
    const char* tip = nullptr;  // a PanelText word shown under it as a HINT row (with Show tips); nullptr for none
};

// Every control the map places, in no particular order; customize_rows_test holds it to the map.
const std::vector<Control>& controls();

// The control that writes a scene param, or null for a field no control has to itself (a palette's amount).
const Control* controlOfField(std::string_view field);

// The words on a control's row.
inline const char* labelOf(const Control& c) { return c.label ? c.label : c.key; }

}  // namespace geode::viz::customize
