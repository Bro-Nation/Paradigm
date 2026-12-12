/*
	File: fn_behaviour_static_crew.sqf
	Author: Tylervip
	Public: No

	Description:
		Assigns a group to crew a static weapon and retries entry if needed.

	Parameter(s):
		_group - Group to run the behaviour on [Group]
		_static - Static weapon to crew [Object]

	Example(s):
		[_group, _static] call para_g_fnc_behaviour_static_crew;
*/

params ["_group", "_static"];

{
	if (_x isNotEqualTo _static) then {
		[_group, _x] call para_g_fnc_behaviour_vehicle_unassign;
	};
} forEach (+(_group getVariable ["behaviourAssignedVehicles", []]));

if (!isNull _static && {alive _static}) then {
	private _claim = [_static, "claimedBy", [grpNull, 0]] call para_g_fnc_ai_public_var_get;
	if ((_claim select 0) isEqualTo _group || {isNull (_claim select 0)} || {serverTime > (_claim select 1)}) then {
		if ((_claim select 0) isEqualTo _group) then {
			[_static, "claimedBy", [_group, serverTime + 10]] call para_g_fnc_ai_public_var_set;
			private _assignedVehicles = _group getVariable ["behaviourAssignedVehicles", []];
			_assignedVehicles pushBackUnique _static;
			_group setVariable ["behaviourAssignedVehicles", _assignedVehicles];
		} else {
			[_group, _static] call para_g_fnc_behaviour_vehicle_assign;
		};
		[_group] call para_g_fnc_behaviour_process_claimed_statics;

		if (!isNull gunner _static && {!isNil {_group getVariable "behaviourCrewGetInRetry"}}) then {
			_group setVariable ["behaviourCrewGetInRetry", nil];
		};
		if (isNull gunner _static && {_static in (_group getVariable ["behaviourAssignedVehicles", []])}) then {
			private _crewIndex = units _group findIf {
				alive _x && {local _x} && {!isPlayer _x} && {vehicle _x isEqualTo _x} && {assignedVehicle _x isEqualTo _static}
			};
			if (_crewIndex > -1) then {
				private _crew = units _group select _crewIndex;
				if (speedMode _group isNotEqualTo "FULL") then {
					_group setSpeedMode "FULL";
				};
				if (!(_group getVariable ["behaviourInCombat", false]) && {behaviour _crew isNotEqualTo "AWARE"}) then {
					_group setBehaviour "AWARE";
				};
				[_group, "AUTO"] call para_g_fnc_behaviour_set_group_stance;
				private _retry = _group getVariable ["behaviourCrewGetInRetry", [objNull, objNull, 0, 0]];
				if (count _retry < 4 || {(_retry select 0) isNotEqualTo _static} || {(_retry select 1) isNotEqualTo _crew}) then {
					_retry = [_static, _crew, 0, diag_tickTime + 60];
				};
				if (isNull gunner _static && {_crew distance2D _static <= 20} && {diag_tickTime >= (_retry select 3)}) then {
					["WARNING", format ["AI crew %1 has not entered static weapon %2", _crew, _static]] call para_g_fnc_log;
					_retry set [3, diag_tickTime + 60];
				};
				if (isNull gunner _static) then {
					_group setVariable ["behaviourCrewGetInRetry", _retry];
				} else {
					_group setVariable ["behaviourCrewGetInRetry", nil];
				};
			} else {
				_group setVariable ["behaviourCrewGetInRetry", nil];
			};
		};
	} else {
		[_group, _static] call para_g_fnc_behaviour_vehicle_unassign;
		_group setVariable ["behaviourCrewGetInRetry", nil];
	};
};
