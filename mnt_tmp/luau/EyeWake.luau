local AssetService=game:GetService("AssetService")
local W,H,K="9","8","1"
W,H,K=tonumber(W),tonumber(H),tonumber(K)
local pal={{0,0,0,0},{127,243,232,170},{184,255,244,255}}
local data="!!!!!!!!!!!!!!!!!!!!!\"\"!!!!!!\"##\"!!!!!\"###\"!!!!!\"\"\"!!!!!!!!!!!!!!!!!!!!!"
local enc="a"
local img=AssetService:CreateEditableImage({Size=Vector2.new(W*K,H*K)})
local buf=buffer.create(W*K*H*K*4)
for y=0,H-1 do for x=0,W-1 do
 local i=y*W+x
 local p
 if enc=="a" then p=pal[string.byte(data,i+1)-32] else p=pal[tonumber(string.sub(data,i*2+1,i*2+2),16)+1] end
 for dy=0,K-1 do for dx=0,K-1 do
  local o=(((y*K+dy)*W*K)+(x*K+dx))*4
  buffer.writeu8(buf,o,p[1]) buffer.writeu8(buf,o+1,p[2]) buffer.writeu8(buf,o+2,p[3]) buffer.writeu8(buf,o+3,p[4])
 end end
end if y%20==0 then task.wait() end end
img:WritePixelsBuffer(Vector2.zero,Vector2.new(W*K,H*K),buf)
local ok,res,id=pcall(function() return AssetService:CreateAssetAsync(img,Enum.AssetType.Image,{Name="EyeWake",Description="Shotgun Chess mystery art"}) end)
return tostring(ok).." "..tostring(res).." "..tostring(id)
