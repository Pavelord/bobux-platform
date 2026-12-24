extends RefCounted

## Do not rewrite authored source with regexes. The metatable supplies four
## Luau results equally for colon, dot, cached method and computed receivers.
const SOURCE := """
		local ray_modes={FindPartOnRay=1, FindPartOnRayWithIgnoreList=2, FindPartOnRayWithWhitelist=3}
		local function legacy_ray(mode,receiver,ray,filter,legacy_terrain,ignore_water)
			if not is_instance(receiver) or not receiver:IsA('WorldRoot') then error('Expected WorldRoot receiver',3) end
			if typeof(ray)~='Ray' then error('Ray expected',3) end
			local list={}
			if mode==1 then
				if filter~=nil and not is_instance(filter) then error('Expected ignore Instance or nil',3) end
				list[1]=filter
			else
				if type(filter)~='table' then error('Expected array of Instances',3) end
				-- The legacy contract truncates a sparse list at its first nil.
				for i=1,65537 do
					local item=rawget(filter,i)
					if item==nil then break end
					if i>65536 or not is_instance(item) then error('Invalid ray filter list',3) end
					list[i]=item
				end
				if mode==3 then ignore_water=legacy_terrain end
			end
			local params=RaycastParams.new()
			if mode==3 then params.IncludeInstances=list else params.ExcludeInstances=list end
			params.IgnoreWater=ignore_water==true
			local hit=receiver:Raycast(ray.Origin,ray.Direction,params)
			if hit~=nil then return hit.Instance,hit.Position,hit.Normal,hit.Material end
			return nil,ray.Origin+ray.Direction,Vector3.zero,Enum.Material.Air
		end
"""
