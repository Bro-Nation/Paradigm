/*
	File: fn_ai_obj_request_crew.sqf
	Author: Savage Game Design
	Rework :Tylervip
	Public: Yes

	Description:
		Requests one AI gunner for a static weapon when the AI manager
		activates nearby objectives. Call on the server after the AI
		subsystem has been initialised. The weapon must have simulation
		enabled. Reuses units within 10 metres or spawns nearby when players
		are outside the direct-spawn exclusion range. Otherwise, reinforcements
		approach on foot. AI and reinforcement limits still apply. An exhausted
		objective remains available to reuse nearby AI until the weapon is removed.

	Parameter(s):
		_vehicle - Live static weapon [Object]

	Returns:
		Objective [Object], or objNull for an invalid weapon.
		Repeated requests for the same weapon return its existing objective.

	Example(s):
		private _objective = [_staticWeapon] call para_s_fnc_ai_obj_request_crew;
		// If the weapon is removed as part of a site, also finish the objective:
		[_objective] call para_s_fnc_ai_obj_finish_objective;
*/

params ["_vehicle"];

if (!isServer || {isNull _vehicle} || {!alive _vehicle} || {!(_vehicle isKindOf "StaticWeapon")}) exitWith {
	["WARNING", "AI crew objective requires a live static weapon on the server"] call para_g_fnc_log;
	objNull
};

private _existingObjective = _vehicle getVariable ["para_s_ai_crew_objective", objNull];
if (!isNull _existingObjective) exitWith {_existingObjective};

private _objective = ["crew", getPos _vehicle] call para_s_fnc_ai_obj_create_objective;
_objective setVariable ["fixed_unit_count", 1];
_objective setVariable ["squad_size", 1];
_objective setVariable ["squad_type", "STANDARD"];
_objective setVariable ["max_reusable_group_size", 1];
_objective setVariable ["vehicle", _vehicle];
_vehicle setVariable ["para_s_ai_crew_objective", _objective];

_objective setVariable ["onAssignScript", {
	params ["_objective", "_group"];
	{
		_x setVariable ["para_s_ai_crew_assignment", _objective];
	} forEach units _group;
	_group setVariable ["orders", ["crew", _objective getVariable "vehicle"], true];
}];

_objective setVariable ["onTick", {
	params ["_objective"];
	private _vehicle = _objective getVariable "vehicle";
	if (isNull _vehicle || {!alive _vehicle}) exitWith {
		[_objective] call para_s_fnc_ai_obj_finish_objective;
	};

	_objective setPos getPos _vehicle;
	private _gunner = gunner _vehicle;
	if (!isNull _gunner && {!alive _gunner} && {(_gunner getVariable ["para_s_ai_crew_assignment", objNull]) isEqualTo _objective}) then {
		moveOut _gunner;
		if (gunner _vehicle isNotEqualTo _gunner) then {
			_gunner setVariable ["para_s_ai_crew_assignment", nil];
		} else {
			if (diag_tickTime >= (_objective getVariable ["crew_corpse_warning_time", 0])) then {
				["WARNING", format ["AI crew objective: unable to remove dead gunner from %1", _vehicle]] call para_g_fnc_log;
				_objective setVariable ["crew_corpse_warning_time", diag_tickTime + 60];
			};
		};
		_gunner = gunner _vehicle;
	};
	private _assignedGroups = _objective getVariable ["assignedGroups", []];
	_objective setVariable ["enabled", isNull _gunner || {group _gunner in _assignedGroups && {!isPlayer _gunner}}];
}];

_objective setVariable ["onDeactivation", {
	params ["_objective"];
	private _vehicle = _objective getVariable "vehicle";
	{
		private _group = _x;
		_group setVariable ["orders", [""], true];
		if (!isNull _vehicle) then {
			[_group, _vehicle] remoteExecCall ["para_g_fnc_behaviour_vehicle_unassign", groupOwner _group];
			{
				if (!isPlayer _x && {vehicle _x isEqualTo _vehicle}) then {
					moveOut _x;
				};
				if ((_x getVariable ["para_s_ai_crew_assignment", objNull]) isEqualTo _objective) then {
					_x setVariable ["para_s_ai_crew_assignment", nil];
				};
			} forEach units _group;
		};
	} forEach (_objective getVariable ["assignedGroups", []]);
}];

_objective setVariable ["onFinish", {
	params ["_objective"];
	{
		if (!isNull _x && {(_x getVariable ["spawningObjective", objNull]) isEqualTo _objective}) then {
			_x setVariable ["spawningObjective", nil];
		};
	} forEach (_objective getVariable ["spawnedUnits", []]);
	private _vehicle = _objective getVariable "vehicle";
	if (!isNull _vehicle && {(_vehicle getVariable ["para_s_ai_crew_objective", objNull]) isEqualTo _objective}) then {
		_vehicle setVariable ["para_s_ai_crew_objective", nil];
	};
}];

_objective
