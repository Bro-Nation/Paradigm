/*
	File: fn_ai_obj_position_in_rock.sqf
	Author: Tylervip
	Public: No

	Description:
		Checks for terrain rock geometry above or intersecting an ATL position.

	Parameter(s):
		_unit - Unit to ignore, or objNull [Object]
		_position - Position ATL [Array]
		_rocks - Nearby terrain rock objects [Array]

	Returns:
		True if a ray intersects one of the rocks [Boolean]
*/

params ["_unit", "_position", "_rocks"];

private _intersectsRock = {
	params ["_start", "_end", ["_nearPosition", []]];
	private _hits = lineIntersectsSurfaces [_start, _end, _unit, objNull, false, -1, "GEOM", "NONE"];
	(_hits findIf {
		((_x select 2) in _rocks || {(_x select 3) in _rocks}) &&
		{_nearPosition isEqualTo [] || {(_x select 0) distance _nearPosition <= 0.5}}
	}) >= 0
};

private _positionASL = ATLToASL _position;
private _start = _positionASL vectorAdd [0, 0, 0.25];
private _top = _start vectorAdd [0, 0, 80];

if ([_start, _top] call _intersectsRock || {[_top, _start] call _intersectsRock}) exitWith {true};

private _blocked = false;
{
	private _center = _positionASL vectorAdd [0, 0, _x];
	{
		private _rayEnd = _center vectorAdd [25 * sin _x, 25 * cos _x, 0];
		_blocked = [_center, _rayEnd, _center] call _intersectsRock || {[_rayEnd, _center, _center] call _intersectsRock};
		if (_blocked) exitWith {};
	} forEach [0, 45, 90, 135, 180, 225, 270, 315];
	if (_blocked) exitWith {};
} forEach [0.25, 1.5];

_blocked
