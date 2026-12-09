/*
	File: fn_ai_obj_boat_cleanup.sqf
	Author: Tylervip
	Public: No

	Description:
		Rechecks reinforcement boats on the server before deleting them. Boats
		last exited by a player use the general cleanup player-distance restriction.

	Parameter(s): none

	Returns: nothing
*/
private _registered = +para_s_ai_obj_spawnedBoats;
private _tracked = [];
{
	private _boat = _x;
	// Keep the occupancy check and deletion in the same unscheduled block.
	isNil {
		if (!isNull _boat) then {
			private _deleteTime = _boat getVariable ["behaviourBoatCleanupTime", -1];
			private _crew = crew _boat;
			private _canClean = if (alive _boat) then {
				_crew isEqualTo []
			} else {
				(_crew findIf {alive _x}) < 0
			};
			if (_canClean) then {
				if (_deleteTime < 0) then {
					_deleteTime = serverTime + 60;
					_boat setVariable ["behaviourBoatCleanupTime", _deleteTime];
				};
				private _claim = [_boat, "claimedBy", [grpNull, 0]] call para_g_fnc_ai_public_var_get;
				private _claimed = !isNull (_claim select 0) && {(_claim select 1) > serverTime};
				if (
					serverTime >= _deleteTime &&
					{!_claimed} &&
					{
						!(_boat getVariable ["behaviourBoatCleanupRangeRestricted", true]) ||
						{(allPlayers inAreaArray [getPos _boat, para_s_cleanup_minPlayerDistance, para_s_cleanup_minPlayerDistance]) isEqualTo []}
					}
				) then {
					if (!alive _boat) then {
						{moveOut _x;} forEach _crew;
					};
					if (crew _boat isEqualTo []) then {
						deleteVehicle _boat;
					} else {
						private _warningTime = _boat getVariable ["behaviourBoatCorpseWarningTime", -1];
						if (_warningTime < 0) then {
							_boat setVariable ["behaviourBoatCorpseWarningTime", serverTime + 15];
						} else {
							if (serverTime >= _warningTime) then {
								["WARNING", format ["AI boat cleanup: unable to move bodies out of wreck %1", _boat]] call para_g_fnc_log;
								_boat setVariable ["behaviourBoatCorpseWarningTime", serverTime + 60];
							};
						};
						_tracked pushBack _boat;
					};
				} else {
					_tracked pushBack _boat;
				};
			} else {
				_boat setVariable ["behaviourBoatCleanupTime", -1];
				_boat setVariable ["behaviourBoatCorpseWarningTime", -1];
				if ((_crew findIf {alive _x}) >= 0) then {
					_boat setVariable ["behaviourBoatCleanupRangeRestricted", true];
				};
				_tracked pushBack _boat;
			};
		};
	};
} forEach _registered;
// Preserve boats registered while the scheduled cleanup was running.
isNil {
	para_s_ai_obj_spawnedBoats = _tracked + (para_s_ai_obj_spawnedBoats - _registered);
};
