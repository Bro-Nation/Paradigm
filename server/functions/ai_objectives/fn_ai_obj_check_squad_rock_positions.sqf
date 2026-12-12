/*
	File: fn_ai_obj_check_squad_rock_positions.sqf
	Author: Tylervip
	Public: No

	Description:
		Relocates squad members detected inside rocks before ownership transfer.
		Optionally enforces a maximum distance from the spawn position.
		Removes units from the supplied array if no clear position is found.

	Parameter(s):
		_squadUnits - Mutable array of squad units [Array]
		_spawnPosition - Original squad spawn position [Array]
		_players - Players that restrict spawn positions [Array]
		_directSpawn - Whether this was a direct objective spawn [Boolean]
		_blockDirectRange - Direct spawn exclusion radius [Number]
		_context - Optional description for diagnostic logs [String]
		_maxDistanceFromSpawn - Optional maximum distance from spawn, or -1 for no limit [Number]
		_checkCrewVisibility - Check multiple heights when relocating crew [Boolean]

	Returns:
		Number of units removed [Number]

	Diagnostics:
		Set para_s_ai_obj_rock_debug to true on the server for detailed logs.
*/

params ["_squadUnits", "_spawnPosition", "_players", "_directSpawn", "_blockDirectRange", ["_context", "unspecified"], ["_maxDistanceFromSpawn", -1], ["_checkCrewVisibility", false]];

private _debug = missionNamespace getVariable ["para_s_ai_obj_rock_debug", false];
private _initialUnitCount = count _squadUnits;
private _rocks = nearestTerrainObjects [_spawnPosition, ["ROCK", "ROCKS"], 125, false, true];
if (_rocks isEqualTo [] && {_maxDistanceFromSpawn < 0 || {_squadUnits findIf {_x distance2D _spawnPosition > _maxDistanceFromSpawn} < 0}}) exitWith {
	if (_debug) then {
		["INFO", format ["AI rock check %1: spawn=%2 units=%3 nearby rocks=0", _context, _spawnPosition, _initialUnitCount]] call para_g_fnc_log;
	};
	0
};

private _canRelocateTo = {
	params ["_position"];
	if (surfaceIsWater _position) exitWith {false};
	if (_maxDistanceFromSpawn >= 0 && {_position distance2D _spawnPosition > _maxDistanceFromSpawn}) exitWith {false};
	if (_directSpawn) exitWith {
		(_players findIf {
			if (_checkCrewVisibility) then {_x distance2D _position <= _blockDirectRange} else {_x distance2D _position < _blockDirectRange}
		}) == -1
	};
	private _visibilityPosition = ATLToASL _position;
	(_players findIf {
		private _observer = _x;
		private _distance = _observer distance2D _position;
		private _insideHardRange = if (_checkCrewVisibility) then {_distance <= 200} else {_distance < 200};
		private _insideSoftRange = if (_checkCrewVisibility) then {_distance <= 600} else {_distance < 600};
		_insideHardRange ||
		{_insideSoftRange && {
			if (_checkCrewVisibility) then {
				([0.25, 0.9, 1.5] findIf {
					lineIntersectsSurfaces [eyePos _observer, _visibilityPosition vectorAdd [0, 0, _x], _observer, vehicle _observer] isEqualTo []
				}) >= 0
			} else {
				lineIntersectsSurfaces [eyePos _observer, _visibilityPosition, _observer] isEqualTo []
			}
		}}
	}) == -1
};

private _rejectedUnits = 0;
private _detectedUnits = 0;
private _relocatedUnits = 0;
{
	private _unit = _x;
	private _originalPosition = getPosATL _unit;
	if ((!(_rocks isEqualTo []) && {[_unit, _originalPosition, _rocks] call para_s_fnc_ai_obj_position_in_rock}) ||
		{_maxDistanceFromSpawn >= 0 && {_originalPosition distance2D _spawnPosition > _maxDistanceFromSpawn}}) then {
		_detectedUnits = _detectedUnits + 1;
		private _unitClass = typeOf _unit;
		private _relocated = false;
		private _attempts = 0;
		private _noEmptyPosition = 0;
		private _failedConstraints = 0;
		private _blockedByRock = 0;
		private _blockedAfterMove = 0;
		for "_attempt" from 1 to 20 do {
			_attempts = _attempt;
			private _searchPosition = if (_maxDistanceFromSpawn >= 0) then {
				_spawnPosition getPos [random _maxDistanceFromSpawn, random 360]
			} else {
				_originalPosition getPos [5 + random 25, random 360]
			};
			private _searchRadius = if (_maxDistanceFromSpawn >= 0) then {2} else {5};
			private _candidate = _searchPosition findEmptyPosition [0, _searchRadius, typeOf _unit];
			if (_candidate isEqualTo []) then {
				_noEmptyPosition = _noEmptyPosition + 1;
			} else {
				if !([_candidate] call _canRelocateTo) then {
					_failedConstraints = _failedConstraints + 1;
				} else {
					if ([_unit, _candidate, _rocks] call para_s_fnc_ai_obj_position_in_rock) then {
						_blockedByRock = _blockedByRock + 1;
					} else {
						_unit setPosATL _candidate;
						_relocated = !([_unit, getPosATL _unit, _rocks] call para_s_fnc_ai_obj_position_in_rock);
						if (!_relocated) then {_blockedAfterMove = _blockedAfterMove + 1;};
					};
				};
			};
			if (_relocated) exitWith {};
		};
		if (_debug) then {
			["INFO", format [
				"AI rock check %1: unit=%2 original=%3 final=%4 relocated=%5 attempts=%6 noEmpty=%7 constraints=%8 rock=%9 afterMove=%10",
				_context, _unitClass, _originalPosition, getPosATL _unit, _relocated, _attempts,
				_noEmptyPosition, _failedConstraints, _blockedByRock, _blockedAfterMove
			]] call para_g_fnc_log;
		};
		if (!_relocated) then {
			_squadUnits deleteAt (_squadUnits find _unit);
			deleteVehicle _unit;
			_rejectedUnits = _rejectedUnits + 1;
		} else {
			_relocatedUnits = _relocatedUnits + 1;
		};
	};
} forEach +_squadUnits;

if (_debug) then {
	["INFO", format [
		"AI rock check %1: spawn=%2 units=%3 nearby rocks=%4 detected=%5 relocated=%6 removed=%7",
		_context, _spawnPosition, _initialUnitCount, count _rocks, _detectedUnits, _relocatedUnits, _rejectedUnits
	]] call para_g_fnc_log;
};

_rejectedUnits
