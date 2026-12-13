params ["_object", "_heightOffset"];

private _bounds = boundingBoxReal _object;
private _bottom = _object modelToWorldWorld [
	(_bounds # 0 # 0 + _bounds # 1 # 0) / 2,
	(_bounds # 0 # 1 + _bounds # 1 # 1) / 2,
	_bounds # 0 # 2
];
private _hits = lineIntersectsSurfaces [
	_bottom vectorAdd [0,0,2],
	_bottom vectorAdd [0,0,-2],
	_object,
	player,
	true,
	-1,
	"VIEW",
	"FIRE",
	false
];
private _previewObjects = [_object] + attachedObjects _object;
private _objectHits = [];
private _terrainHits = [];
{
	_x params ["_position", "_normal", "_hitObject", "_parentObject"];
	if ((_normal # 2) > 0 && {!(_hitObject in _previewObjects)} && {!(_parentObject in _previewObjects)}) then {
		private _candidate = [abs ((_position # 2) - (_bottom # 2)), _position # 2];
		if (isNull _hitObject && {isNull _parentObject}) then {
			_terrainHits pushBack _candidate;
		} else {
			_objectHits pushBack _candidate;
		};
	};
} forEach _hits;

private _candidates = if (_objectHits isEqualTo []) then {_terrainHits} else {_objectHits};
if (_candidates isEqualTo []) exitWith {[]};
_candidates sort true;
[(_candidates # 0 # 1) + _heightOffset - (getPosWorld _object # 2)]
