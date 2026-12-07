/*
    File: fn_ai_obj_reinforce.sqf
    Author:  Savage Game Design
    Modified: @dijksterhuis
    Public: No
    
    Description:
        Reinforces an objective with X units from its reinforcements
    
    Parameter(s):
		_objective - Objective to reinforce [Object]
		_unitCount - Number of units to send [Number]
    
    Returns:
		Number of units created [Number]
    
    Example(s):
		[_myObjective, 30, _nearestPool] call para_s_fnc_ai_obj_reinforce;
*/
params ["_objective", "_unitCount", ["_players", allPlayers select {side _x != east}]];

if (_unitCount <= 0) exitWith {0};

private _objectivePos = getPos _objective;

//Can we do a direct reinforce, or are players too close?
private _blockDirectRange = para_s_ai_obj_reinforce_block_direct_spawn_range;

//Spawn types:
//- DIRECT: On the point
//- FOOT: Units spawn a distance away, and are forced to run in on foot.

private _enabledSpawnTypes = _objective getVariable ["enabled_spawn_types", ["DIRECT", "FOOT"]];

private _spawnPosition = [];
private _directSpawn = false;

//Direct spawn if no players blocking it.
if ("DIRECT" in _enabledSpawnTypes && {count (_players inAreaArray [getPos _objective, _blockDirectRange, _blockDirectRange]) <= 0}) then 
{
	//World position because we're using simple objects
	_spawnPosition = _objectivePos;
	_directSpawn = true;
};

//Foot spawn if no other option.
if (_spawnPosition isEqualTo []) then 
{
	private _validAttackAngles = [getPos _objective] call para_g_fnc_spawning_valid_attack_angles;
	private _tracerDirection = (_validAttackAngles select 0) + random ((_validAttackAngles select 1) - (_validAttackAngles select 0));
	private _tracerResult = [_objectivePos, _players,  _tracerDirection, 300] call para_g_fnc_spawning_find_valid_position_tracer;
	if !(_tracerResult isEqualTo []) then {_spawnPosition = _tracerResult select 0;};
};

if (_spawnPosition isEqualTo []) exitWith {
	if (diag_tickTime >= (_objective getVariable ["rock_spawn_warning_time", 0])) then {
		["WARNING", format ["AI objective %1: no reinforcement spawn position found", _objective getVariable "id"]] call para_g_fnc_log;
		_objective setVariable ["rock_spawn_warning_time", diag_tickTime + 60];
	};
	0
};

private _spawnInWater = surfaceIsWater _spawnPosition;
private _squadType = _objective getVariable "squad_type";

private _groups = [];
private _units = [];
private _rejectedUnits = 0;

private _checkSquadPositions = {
	params ["_squadUnits", "_group"];
	_rejectedUnits = _rejectedUnits + ([
		_squadUnits, _spawnPosition, _players, _directSpawn, _blockDirectRange,
		format ["objective=%1 type=%2 direct=%3", _objective getVariable "id", _objective getVariable "type", _directSpawn]
	] call para_s_fnc_ai_obj_check_squad_rock_positions);
	if (_spawnInWater && {!(_squadUnits isEqualTo [])}) then {
		[_squadUnits, _group, _spawnPosition, _players, _directSpawn, _blockDirectRange, _objectivePos] call para_s_fnc_ai_obj_spawn_squad_boat;
	};
};

[
	_unitCount,
	_objective getVariable "squad_size",
	{
		params ["_squadSize"];
		private _squadComposition = [_squadType, east, _squadSize, _spawnPosition] call para_g_fnc_spawning_get_squad_composition;
		private _squad = [_squadComposition, east, _spawnPosition, _checkSquadPositions] call para_s_fnc_loadbal_create_squad;
		if ((_squad # 0) isEqualTo []) then {
			if (!isNull (_squad # 1)) then {deleteGroup (_squad # 1);};
		} else {
			_groups pushBack (_squad # 1);
			_units append (_squad # 0);
		};
	}
] call para_s_fnc_ai_obj_create_squads_from_unit_count;

if (_rejectedUnits > 0 && {diag_tickTime >= (_objective getVariable ["rock_spawn_warning_time", 0])}) then {
	["WARNING", format ["AI objective %1: removed %2 units with no clear position near %3", _objective getVariable "id", _rejectedUnits, _spawnPosition]] call para_g_fnc_log;
	_objective setVariable ["rock_spawn_warning_time", diag_tickTime + 60];
};

[_groups] call para_s_fnc_ai_obj_give_group_ownership;

// Record which objective's reinforcement pool the unit was spawned from.
{
	_x setVariable ["spawningObjective", _objective];
} forEach _units;

// Record spawned units for the objective, so we can reference later and avoid over-spawning units.
_objective setVariable ["spawnedUnits", ((_objective getVariable ["spawnedUnits", []]) - [objNull]) + _units];

{
	[_x, _objective] call para_s_fnc_ai_obj_assign_to_objective;
} forEach _groups;

count _units