/*
	File: fn_ai_obj_spawn_squad_boat.sqf
	Author: Tylervip
	Public: No

	Description:
		Creates transport for a validated squad while its units are still server-local.
		Units that cannot be transported are removed from the supplied array.

	Parameter(s):
		_units - Mutable array of squad units [Array]
		_group - Squad group [Group]
		_spawnPosition - Original squad spawn position [Array]
		_players - Players that restrict spawn positions [Array]
		_directSpawn - Whether this was a direct objective spawn [Boolean]
		_blockDirectRange - Direct spawn exclusion radius [Number]
		_targetPosition - Position to face on spawn, if supplied [Array]

	Returns:
		Created boats [Array]
*/
params ["_units", "_group", "_spawnPosition", "_players", "_directSpawn", "_blockDirectRange", ["_targetPosition", []]];

private _capacity = 5;
private _boatCount = ceil ((count _units) / _capacity);
private _boats = [];
private _families = [
	["vn_o_boat_02_mg_00", "vn_o_boat_02_mg_01", "vn_o_boat_02_mg_02", "vn_o_boat_02_mg_03", "vn_o_boat_02_mg_04"],
	["vn_o_boat_01_mg_00", "vn_o_boat_01_mg_01", "vn_o_boat_01_mg_02", "vn_o_boat_01_mg_03", "vn_o_boat_01_mg_04"]
];

for "_boatIndex" from 1 to _boatCount do {
	private _boat = objNull;
	{
		private _available = _x select {isClass (configFile >> "CfgVehicles" >> _x)};
		if !(_available isEqualTo []) then {
			private _class = selectRandom _available;
			isNil {
				_boat = createVehicle [_class, [_spawnPosition # 0, _spawnPosition # 1, 1000], [], 0, "CAN_COLLIDE"];
				if (!isNull _boat) then {
					_boat enableSimulationGlobal false;
					_boat setVariable ["behaviourBoatSpawnPending", true];
				};
			};
			if (!isNull _boat) then {
				_boat setVectorUp [0, 0, 1];
				private _box = boundingBoxReal _boat;
				private _min = _box # 0;
				private _max = _box # 1;
				private _radius = sqrt (((abs (_min # 0) max abs (_max # 0)) ^ 2) + ((abs (_min # 1) max abs (_max # 1)) ^ 2));
				private _position = [];
				for "_attempt" from 0 to 29 do {
					private _candidate = if (_attempt == 0) then {
						_spawnPosition
					} else {
						_spawnPosition getPos [5 + random 40, random 360]
					};
					private _blockedByPlayer = if (_directSpawn) then {
						_players findIf {_x distance2D _candidate < _blockDirectRange} >= 0
					} else {
						_players findIf {
							_x distance2D _candidate < 200 ||
							{_x distance2D _candidate < 600 && {lineIntersectsSurfaces [eyePos _x, AGLToASL _candidate, _x] isEqualTo []}}
						} >= 0
					};
					if (
						!_blockedByPlayer &&
						{surfaceIsWater _candidate} &&
						{getTerrainHeightASL _candidate < -1} &&
						{nearestTerrainObjects [_candidate, ["ROCK", "ROCKS"], 5, false, true] isEqualTo []}
					) then {
						// Check and place atomically so concurrent squad spawns cannot select the same space.
						isNil {
							private _blockedByBoat = (entities "Ship") findIf {
								_x != _boat && {!(_x getVariable ["behaviourBoatSpawnPending", false])} && {
									private _otherBox = boundingBoxReal _x;
									private _otherMin = _otherBox # 0;
									private _otherMax = _otherBox # 1;
									private _otherRadius = sqrt (
										((abs (_otherMin # 0) max abs (_otherMax # 0)) ^ 2) +
										((abs (_otherMin # 1) max abs (_otherMax # 1)) ^ 2) +
										((abs (_otherMin # 2) max abs (_otherMax # 2)) ^ 2)
									);
									_candidate distance2D (_x modelToWorldWorld [0, 0, 0]) < _radius + _otherRadius + 2
								}
							} >= 0;
							if (
								!_blockedByBoat &&
								{nearestObjects [_candidate, ["Ship", "LandVehicle", "Air", "House"], 10] isEqualTo []}
							) then {
								if (count _targetPosition >= 2 && {_candidate distance2D _targetPosition > 0}) then {
									_boat setDir (_candidate getDir _targetPosition);
								};
								_boat setPosASL [_candidate # 0, _candidate # 1, 0.5 - ((_min # 2) min 0)];
								_boat setVariable ["behaviourBoatSpawnPending", false];
								_boat enableSimulationGlobal true;
								_position = _candidate;
							};
						};
					};
					if !(_position isEqualTo []) exitWith {};
				};
				if (_position isEqualTo [] || {!alive _boat} || {!surfaceIsWater getPos _boat}) then {
					deleteVehicle _boat;
					_boat = objNull;
				};
			};
		};
		if (!isNull _boat) exitWith {};
	} forEach _families;
	if (isNull _boat) then {
		["WARNING", format ["AI boat spawn: unable to create boat %1 of %2 near %3", _boatIndex, _boatCount, _spawnPosition]] call para_g_fnc_log;
	} else {
		_boats pushBack _boat;
	};
};

private _failed = 0;
{
	private _unit = _x;
	private _boat = objNull;
	if (count _boats > 0 && {_forEachIndex < _capacity * count _boats}) then {
		_boat = _boats select (_forEachIndex mod count _boats);
	};
	private _role = "";
	if (!isNull _boat) then {
		if (isNull driver _boat) then {
			_unit assignAsDriver _boat;
			_unit moveInDriver _boat;
			_role = "driver";
		} else {
			if (isNull gunner _boat) then {
				_unit assignAsGunner _boat;
				_unit moveInGunner _boat;
				_role = "gunner";
			};
			if (vehicle _unit != _boat) then {
				unassignVehicle _unit;
				_unit assignAsCargo _boat;
				_unit moveInCargo _boat;
				_role = "cargo";
			};
		};
	};
	if (isNull _boat || {vehicle _unit != _boat}) then {
		unassignVehicle _unit;
		_units deleteAt (_units find _unit);
		deleteVehicle _unit;
		_failed = _failed + 1;
	} else {
		_unit setVariable ["behaviourBoatSeat", [_boat, _role], true];
	};
} forEach +_units;

if (_failed > 0) then {
	["WARNING", format ["AI boat spawn: removed %1 units that could not be transported near %2", _failed, _spawnPosition]] call para_g_fnc_log;
};

{
	private _boat = _x;
	if (crew _boat isEqualTo []) then {
		deleteVehicle _boat;
	} else {
		_boat setVariable ["behaviourOwnerGroup", _group, true];
		_boat setVariable ["behaviourBoatReleased", false, true];
		_boat addMPEventHandler ["MPKilled", {
			params ["_boat"];
			if (isServer) then {
				_boat setVariable ["behaviourBoatInvalid", true, true];
				if ((crew _boat findIf {alive _x}) < 0) then {
					_boat setVariable ["behaviourBoatCleanupTime", serverTime + 60];
				};
			};
		}];
		_boat addEventHandler ["Deleted", {
			params ["_boat"];
			_boat setVariable ["behaviourBoatInvalid", true, true];
		}];
		_boat addEventHandler ["GetOut", {
			params ["_boat", "_role", "_unit"];
			private _playerCrew = (_boat getVariable ["behaviourBoatPlayerCrew", []]) - [objNull];
			if ((crew _boat findIf {_x != _unit && {alive _x}}) < 0) then {
				_boat setVariable ["behaviourBoatCleanupRangeRestricted", isNull _unit || {isPlayer _unit} || {_unit in _playerCrew}];
			};
			_boat setVariable ["behaviourBoatPlayerCrew", _playerCrew - [_unit]];
			if (
				(_boat getVariable ["behaviourBoatCleanupTime", -1]) < 0 &&
				{if (alive _boat) then {crew _boat isEqualTo []} else {(crew _boat findIf {alive _x}) < 0}}
			) then {
				_boat setVariable ["behaviourBoatCleanupTime", serverTime + 60];
			};
		}];
		_boat addEventHandler ["GetIn", {
			params ["_boat", "_role", "_unit"];
			if (isPlayer _unit) then {
				private _playerCrew = (_boat getVariable ["behaviourBoatPlayerCrew", []]) - [objNull];
				_playerCrew pushBackUnique _unit;
				_boat setVariable ["behaviourBoatPlayerCrew", _playerCrew];
			};
			_boat setVariable ["behaviourBoatCleanupTime", -1];
			_boat setVariable ["behaviourBoatCleanupRangeRestricted", true];
			_boat setVariable ["behaviourBoatCorpseWarningTime", -1];
		}];
		[_group, _boat] call para_g_fnc_behaviour_vehicle_assign;
		para_s_ai_obj_spawnedBoats pushBack _boat;
	};
} forEach _boats;

_boats = _boats select {!isNull _x};
_group setVariable ["behaviourAssignedVehicles", +(_group getVariable ["behaviourAssignedVehicles", []]), true];
_group setVariable ["behaviourAssignedBoats", _boats, true];
_group setVariable ["behaviourBoatBoardingPending", !(_boats isEqualTo []), true];
_group setVariable ["behaviourSpawnedInBoat", !(_boats isEqualTo []), true];

_boats
