/*
	File: fn_behaviour_boats.sqf
	Author: Tylervip
	Public: No

	Description:
		Controls reinforcement boats on the machine that owns their group.

	Parameter(s):
		_group - Group using the boats [Group]

	Returns:
		True while at least one boat is still in use [Boolean]
*/
params ["_group"];

private _boats = +(_group getVariable ["behaviourAssignedBoats", []]);
if (_boats isEqualTo []) exitWith {false};

if (_group getVariable ["behaviourBoatBoardingPending", false]) then {
	{
		private _unit = _x;
		private _seat = _unit getVariable ["behaviourBoatSeat", []];
		if !(_seat isEqualTo []) then {
			_seat params ["_boat", "_role", ["_turretPath", []]];
			if (!isNull _boat && {alive _boat} && {vehicle _unit != _boat}) then {
				switch (_role) do {
					case "driver": {_unit assignAsDriver _boat; _unit moveInDriver _boat;};
					case "gunner": {_unit assignAsGunner _boat; _unit moveInGunner _boat;};
					case "cargo": {_unit assignAsCargo _boat; _unit moveInCargo _boat;};
					case "turret": {_unit assignAsTurret [_boat, _turretPath]; _unit moveInTurret [_boat, _turretPath];};
				};
				if (vehicle _unit != _boat) then {
					["WARNING", format ["AI boat spawn: unable to restore %1 to %2 after ownership transfer", _unit, _boat]] call para_g_fnc_log;
					unassignVehicle _unit;
					deleteVehicle _unit;
				};
			};
		};
	} forEach units _group;
	private _moveReadyTime = serverTime + 0.5;
	{
		if (!isNull _x) then {
			_x setVariable ["behaviourBoatMoveTime", _moveReadyTime, true];
		};
	} forEach _boats;
	_group setVariable ["behaviourBoatBoardingPending", false, true];
};

private _orders = _group getVariable ["orders", [""]];
private _destination = [];
if (count _orders > 1) then {
	private _target = _orders select 1;
	if (_target isEqualType [] && {count _target >= 2}) then {_destination = _target;};
	if (_target isEqualType objNull && {!isNull _target}) then {_destination = getPos _target;};
};

private _remaining = [];
{
	private _boat = _x;
	if (isNull _boat) then {
		_group setVariable ["behaviourAssignedVehicles", (_group getVariable ["behaviourAssignedVehicles", []]) - [objNull], true];
	} else {
		private _claim = [_boat, "claimedBy", [grpNull, 0]] call para_g_fnc_ai_public_var_get;
		private _claimedByOther = (_claim select 0) != grpNull && {(_claim select 0) != _group} && {(_claim select 1) > serverTime};
		private _aboard = units _group select {vehicle _x isEqualTo _boat};
		if (!alive _boat || {_boat getVariable ["behaviourBoatInvalid", false]} || {_claimedByOther} || {_aboard isEqualTo []}) then {
			if (_aboard isEqualTo [] && {crew _boat isEqualTo []} && {_boat getVariable ["behaviourBoatDisembarking", false]}) then {
				_group leaveVehicle _boat;
			};
			[_group, _boat] call para_g_fnc_behaviour_vehicle_unassign;
			_boat setVariable ["behaviourBoatReleased", true, true];
		} else {
			private _assigned = _group getVariable ["behaviourAssignedVehicles", []];
			if !(_boat in _assigned) then {
				_assigned pushBack _boat;
				_group setVariable ["behaviourAssignedVehicles", _assigned, true];
			};

			if (_boat getVariable ["behaviourBoatDisembarking", false]) then {
				if (serverTime >= (_boat getVariable ["behaviourBoatGetOutTime", 0])) then {
					{[_x] orderGetIn false; unassignVehicle _x; doGetOut _x;} forEach _aboard;
					_boat setVariable ["behaviourBoatGetOutTime", serverTime + 3];
				};
			} else {
				private _startDisembarking = {
					_boat setVariable ["behaviourBoatDisembarking", true, true];
					{[_x] orderGetIn false;} forEach _aboard;
					if ((crew _boat findIf {isPlayer _x || {group _x != _group}}) < 0) then {
						_group leaveVehicle _boat;
					} else {
						["WARNING", format ["AI boat behaviour: cannot release %1 from %2 while other occupants are aboard", _boat, _group]] call para_g_fnc_log;
					};
					{unassignVehicle _x; doGetOut _x;} forEach _aboard;
					_boat setVariable ["behaviourBoatGetOutTime", serverTime + 3];
				};
				private _watchMode = "";
				private _moveIssued = false;
				{
					private _role = _x;
					private _driver = driver _boat;
					if (_role isEqualTo "driver" || {!isNull _driver && {alive _driver}}) then {
						private _occupant = if (_role isEqualTo "driver") then {driver _boat} else {gunner _boat};
						if (isNull _occupant || {!alive _occupant}) then {
							private _candidates = _aboard select {
								alive _x && {!isPlayer _x} && {local _x} && {_x isNotEqualTo driver _boat}
							};
							if (_role isEqualTo "driver") then {
								private _passengers = _candidates select {_x isNotEqualTo gunner _boat};
								if !(_passengers isEqualTo []) then {_candidates = _passengers;};
							};
							private _retryKey = if (_role isEqualTo "driver") then {"behaviourBoatDriverRetryTime"} else {"behaviourBoatGunnerRetryTime"};
							private _warningKey = if (_role isEqualTo "driver") then {"behaviourBoatDriverWarningTime"} else {"behaviourBoatGunnerWarningTime"};
							if !(_candidates isEqualTo []) then {
								if (serverTime >= (_boat getVariable [_retryKey, 0])) then {
									if (!isNull _occupant && {!alive _occupant} && {!isPlayer _occupant}) then {
										private _seat = _occupant getVariable ["behaviourBoatSeat", []];
										if (count _seat > 0 && {(_seat select 0) isEqualTo _boat}) then {
											moveOut _occupant;
										};
									};
									_occupant = if (_role isEqualTo "driver") then {driver _boat} else {gunner _boat};
									if (isNull _occupant) then {
										private _replacement = _candidates select 0;
										if (_role isEqualTo "driver") then {
											_replacement assignAsDriver _boat;
											_replacement action ["MoveToDriver", _boat];
										} else {
											_replacement assignAsGunner _boat;
											_replacement action ["MoveToGunner", _boat];
										};
									};
									_boat setVariable [_retryKey, serverTime + 5];
								};
							};
							_occupant = if (_role isEqualTo "driver") then {driver _boat} else {gunner _boat};
							if ((isNull _occupant || {!alive _occupant}) && {(_role isEqualTo "driver" || {!(_candidates isEqualTo [])})} && {serverTime >= (_boat getVariable [_warningKey, 0])}) then {
								["WARNING", format ["AI boat behaviour: awaiting %1 replacement for %2", _role, _boat]] call para_g_fnc_log;
								_boat setVariable [_warningKey, serverTime + 120];
							};
						} else {
							if (_occupant in _aboard && {!isPlayer _occupant} && {local _occupant}) then {
								private _seat = _occupant getVariable ["behaviourBoatSeat", []];
								if (count _seat > 1 && {(_seat select 0) isEqualTo _boat} && {(_seat select 1) isNotEqualTo _role}) then {
									_occupant setVariable ["behaviourBoatSeat", [_boat, _role, []], true];
								};
							};
						};
					};
				} forEach ["driver", "gunner"];
				if !(_destination isEqualTo []) then {
					if (surfaceIsWater _destination) then {
						if (_boat distance2D _destination > 20) then {
							_watchMode = "MOVE";
						};
						if (serverTime >= (_boat getVariable ["behaviourBoatMoveTime", 0]) && {!isNull driver _boat} && {alive driver _boat}) then {
							private _destinationPosition = [_destination # 0, _destination # 1, 0];
							[_group, "BEHAVIOUR_BOAT_MOVE", "MOVE", AGLtoASL _destinationPosition, -1] call para_g_fnc_behaviour_waypoint;
							_boat setVariable ["behaviourBoatMoveTime", serverTime + 15];
							_moveIssued = true;
						};
					} else {
						private _lastDestination = _boat getVariable ["behaviourBoatSearchDestination", []];
						if (_lastDestination isEqualTo [] || {_lastDestination distance2D _destination > 25}) then {
							_boat setVariable ["behaviourBoatSearchTime", 0];
						};
						if (serverTime >= (_boat getVariable ["behaviourBoatSearchTime", 0])) then {
							private _boatPosition = getPos _boat;
							private _direction = _boatPosition getDir _destination;
							private _limit = (_boatPosition distance2D _destination) min 1500 max 20;
							private _landing = [];
							{
								private _bearing = _direction + _x;
								for "_distance" from 10 to _limit step 10 do {
									private _sample = _boatPosition getPos [_distance, _bearing];
									if !(surfaceIsWater _sample) exitWith {
										private _inland = _sample getPos [10, _bearing];
										private _left = _inland getPos [5, _bearing - 90];
										private _right = _inland getPos [5, _bearing + 90];
										private _empty = _inland findEmptyPosition [0, 5, typeOf leader _group];
										if (
											!surfaceIsWater _inland &&
											{!surfaceIsWater _left} &&
											{!surfaceIsWater _right} &&
											{(surfaceNormal _inland select 2) > 0.8} &&
											{!(_empty isEqualTo [])} &&
											{!surfaceIsWater _empty} &&
											{nearestTerrainObjects [_empty, ["ROCK", "ROCKS"], 5, false, true] isEqualTo []}
										) then {
											_landing = _empty;
										};
									};
								};
								if !(_landing isEqualTo []) exitWith {};
							} forEach [0, -30, 30, -60, 60];
							_boat setVariable ["behaviourBoatLanding", _landing];
							_boat setVariable ["behaviourBoatSearchDestination", _destination];
							_boat setVariable ["behaviourBoatSearchTime", serverTime + 30];
							if (_landing isEqualTo [] && {serverTime >= (_boat getVariable ["behaviourBoatShoreWarningTime", 0])}) then {
								["WARNING", format ["AI boat behaviour: no suitable shore found for %1 toward %2", _boat, _destination]] call para_g_fnc_log;
								_boat setVariable ["behaviourBoatShoreWarningTime", serverTime + 120];
							};
						};

						private _landing = _boat getVariable ["behaviourBoatLanding", []];
						if !(_landing isEqualTo []) then {
							if (_boat distance2D _landing <= 20 && {abs speed _boat < 8}) then {
								call _startDisembarking;
							} else {
								_watchMode = "MOVE";
								if (serverTime >= (_boat getVariable ["behaviourBoatMoveTime", 0]) && {!isNull driver _boat} && {alive driver _boat}) then {
									private _landingPosition = [_landing # 0, _landing # 1, 0];
									[_group, "BEHAVIOUR_BOAT_LANDING", "MOVE", AGLtoASL _landingPosition, -1] call para_g_fnc_behaviour_waypoint;
									_boat setVariable ["behaviourBoatMoveTime", serverTime + 15];
									_moveIssued = true;
								};
							};
						} else {
							_watchMode = "NO_SHORE";
						};
					};
				};

				if (isNull driver _boat || {!alive driver _boat}) then {
					_watchMode = "NO_DRIVER";
				};
				private _watch = _boat getVariable ["behaviourBoatStuckWatch", []];
				if (_watchMode isEqualTo "") then {
					if !(_watch isEqualTo []) then {
						_boat setVariable ["behaviourBoatStuckWatch", nil, true];
					};
				} else {
					private _newWatch = _watch isEqualTo [] ||
						{(_watch # 0) != _watchMode} ||
						{_watchMode isEqualTo "MOVE" && {(_watch # 3) != driver _boat}};
					if (_newWatch) then {
						if (_watchMode in ["NO_SHORE", "NO_DRIVER"] || {_moveIssued}) then {
							_boat setVariable ["behaviourBoatStuckWatch", [_watchMode, serverTime, getPos _boat, driver _boat], true];
						} else {
							if !(_watch isEqualTo []) then {
								_boat setVariable ["behaviourBoatStuckWatch", nil, true];
							};
						};
					} else {
						if (serverTime - (_watch # 1) >= 15) then {
							if (_watchMode in ["NO_SHORE", "NO_DRIVER"] || {_boat distance2D (_watch # 2) < 5}) then {
								if (abs speed _boat < 2) then {
									["WARNING", format ["AI boat behaviour: disembarking %1 after 15 seconds (%2)", _boat, _watchMode]] call para_g_fnc_log;
									_boat setVariable ["behaviourBoatStuckWatch", nil, true];
									call _startDisembarking;
								};
							} else {
								_boat setVariable ["behaviourBoatStuckWatch", [_watchMode, serverTime, getPos _boat, driver _boat], true];
							};
						};
					};
				};
			};
			_remaining pushBack _boat;
		};
	};
} forEach _boats;

if !(_remaining isEqualTo _boats) then {
	_group setVariable ["behaviourAssignedVehicles", +(_group getVariable ["behaviourAssignedVehicles", []]), true];
	_group setVariable ["behaviourAssignedBoats", _remaining, true];
	_group setVariable ["behaviourSpawnedInBoat", !(_remaining isEqualTo []), true];
};
_group setVariable ["behaviourUnitsAssignedVehicles", units _group select {!isNull assignedVehicle _x}];

!(_remaining isEqualTo [])
