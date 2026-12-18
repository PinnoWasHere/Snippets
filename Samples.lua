-- Static, non-interactive illustrations of the supported Daylight settings.
-- Never create game units, secure buttons, or temporary overrides here.
local _, S = ...
local G, api = S.Gallery, S.api
if not G then return end
local H = _G.DaylightUI
local T = {}
G.Sample = T

local media = "Interface\\AddOns\\DaylightUI\\Media\\"
local plain = "Interface\\Buttons\\WHITE8x8"
local white, cream, ink = {1,.98,.94}, {.82,.76,.64}, {.045,.045,.057}
local blue, mint, gold, rose = {.27,.66,1}, {.28,.86,.69}, {1,.75,.32}, {.95,.36,.38}
local classes = {"MAGE","DRUID","PRIEST","WARLOCK","ROGUE"}
local people = {"Mira","Bracken","Aster","Lyra","Rook"}
local powerKind = { ROGUE="ENERGY", WARRIOR="RAGE" }
local function number(v, fallback, lo, hi)
    if type(v)~="number" or v~=v then return fallback end
    return math.max(lo or 0,math.min(hi or 2048,v))
end
local function rgb(c,default)
    if type(c)=="table" and number(c[1],nil,0,1) and number(c[2],nil,0,1) and number(c[3],nil,0,1)
        and c[1]>=0 and c[2]>=0 and c[3]>=0 and c[1]<=1 and c[2]<=1 and c[3]<=1 then return c end
    return default
end
local function shade(c,n)
    return {math.min(1,c[1]*n),math.min(1,c[2]*n),math.min(1,c[3]*n)}
end
local function tint(t,c,alpha)
    t:SetVertexColor(c[1],c[2],c[3],alpha or 1)
end
local function color(c,a) return CreateColor(c[1],c[2],c[3],a or 1) end
local function classColor(k) return rgb({api.ClassColor(k)},blue) end

-- Each visible tile owns a small reusable pool. Reposition / repaint rather
-- than accumulating WoW regions while paging through hundreds of looks.
local function place(p,r,x,y,w,h)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
    r:SetSize(math.max(.5,w),math.max(.5,h))
    r:Show()
    return r
end

local function texture(p,x,y,w,h,layer)
    local i = p.nt+1
    p.nt = i
    local r = p.images[i]
    if not r then
        r = p:CreateTexture(nil,"ARTWORK")
        p.images[i] = r
    end
    r:SetDrawLayer("ARTWORK",layer or 0)
    r:SetTexCoord(0,1,0,1)
    if r.cut then r:RemoveMaskTexture(r.cut) r.cut = nil end
    if r.leftCut then r:RemoveMaskTexture(r.leftCut) r.leftCut = nil end
    return place(p,r,x,y,w,h)
end
local function box(p,x,y,w,h,c,a,layer)
    local t = texture(p,x,y,w,h,layer)
    t:SetTexture(plain)
    tint(t,c,a)
    return t
end
local function picture(p,file,x,y,w,h,c,a,layer)
    local t = texture(p,x,y,w,h,layer or 2)
    t:SetTexture(file)
    tint(t,c or white,a)
    return t
end
local function ramp(p,x,y,w,h,first,last,level,vertical)
    local t = box(p,x,y,w,h,white,1,level)
    if t.SetGradient and CreateColor then
        t:SetGradient(vertical and "VERTICAL" or "HORIZONTAL",color(first),color(last))
    else tint(t,last) end
    return t
end
local function text(p,x,y,w,h,s,size,c,align,font)
    if w<5 or h<3 then return end
    local i=p.ns+1
    p.ns=i
    local r=p.letters[i]
    if not r then
        r=S.UI.text(p,"small","LEFT")
        r:SetDrawLayer("OVERLAY",2)
        p.letters[i]=r
    end
    local path=api.Font()
    if type(font)=="string" and not font:find("[|%c]") and #font<100 and api.FontFile then
        path = api.FontFile(font) or path
    end
    local px=math.floor(math.max(7,math.min(size,h+1))+.5)
    if r.sampleSize~=px or r.sampleFont~=path then
        r:SetFont(path,px,"OUTLINE")
        r.sampleSize,r.sampleFont=px,path
    end
    r:SetJustifyH(align or "LEFT")
    S.UI.ink(r,c or white)
    r:SetText(s)
    return place(p,r,x,y,w,h)
end

function T.New(parent,x,y,w,h)
    local p = S.UI.place(CreateFrame("Frame",nil,parent),x,y,w,h)
    p:SetClipsChildren(true)
    p.images,p.letters,p.cuts,p.width,p.height={},{},{},w,h
    p.nt,p.ns,p.nc=0,0,0
    p.big=w>300
    return p
end
function T.Clear(p)
    for i=1,p.nt do p.images[i]:Hide() end
    for i=1,p.ns do p.letters[i]:Hide() end
    for i=1,p.nc do p.cuts[i]:SetTexture(plain,"CLAMP","CLAMP") end
    p.nt,p.ns,p.nc=0,0,0
end

local iconRows={buffs=true,debuffs=true,reminders=true,procs=true,cooldowns=true,totems=true}
local keyGroups={swing="cast",xp="bars",rep="bars",druid="bars",combo="bars",micro="bars",bags="bars"}
function T.Group(item)
    if item.slot=="auras" or iconRows[item.key] then return "auras" end
    if item.slot=="power" or item.slot=="health" then return item.slot end
    if item.family=="unit" or item.family=="plate" then return "frames" end
    if item.family=="cast" then return "cast" end
    if item.family=="bar" then return "bars" end
    return keyGroups[item.key] or "hud"
end

local roots={swing="swing.",map="map.",xp="xp.",rep="rep.",data="data.",databar="databar.",
    buffs="settings.",debuffs="settings.debuff.",
    reminders="settings.reminder.",druid="druid.",combo="combo."}
local function root(item)
    if item.family=="meter" then
        local t=S.DraftTarget(item)
        return t and t.prefix or "meter."
    end
    if item.family=="hud" then return roots[item.key] or "" end
    if item.slot=="auras" and item.family=="unit" then
        if item.values[item.key.."Auras.buffSize"] then return item.key.."Auras." end
        return item.key..".auras."
    end
    return item.key~="" and item.key.."." or ""
end
function T.Model(item,source)
    local prefix, values = root(item), item.values
    local overrides={}
    if source then
        for _,set in pairs(item.localize) do
            if type(set)=="table" then for k,v in pairs(set) do overrides[k]=v end end
        end
    end
    local function get(k)
        local path=prefix..k
        if overrides[path]~=nil then return overrides[path] end
        return values[path]
    end
    local function n(k,default,min,max) return number(get(k),default,min,max) end
    return { key=item.key, slot=item.slot, group=T.Group(item), family=item.family,
        global=function(k) return values[k] end,
        get=get, n=n, width=n("width",187,10,1000), height=n("height",43,2,800) }
end

local function gradient(key, fallback)
    local g=H.Gradients
    if g and g.Has and g.Has(key) and g.RGB then
        local a,b=g.RGB(key)
        return {rgb(a,shade(fallback,.5)),rgb(b,fallback)}
    end
    return {shade(fallback,.56),fallback}
end
local function custom(read,prefix,fallback)
    local stops={}
    for i=1,number(read(prefix..".count"),2,2,5) do
        stops[i]=rgb(read(prefix..".c"..i),fallback)
    end
    return stops
end
local function fill(m,power,class)
    local get=m.get
    local k=power and "power" or "health"
    local prefix=power and "colorPower" or "colorHealth"
    local mode=get(prefix)
    if m.family=="plate" then prefix=k mode=get(k.."Color") or get(k) end
    local resource=powerKind[class] or "MANA"
    local base=power and rgb({H.Style.PowerColor(resource)},blue) or classColor(class)
    local field = prefix.."Custom"
    if mode=="global" then
        get=function(path) return api.GetSetting("UnitFrames","colors."..path) end
        prefix,mode,field=k,get(k),k.."Color"
    end
    if mode=="custom" then return {rgb(get(field),base)} end
    if mode=="customGradient" then return custom(get,prefix.."Gradient",base) end
    if mode=="accent" then return {rgb({api.Accent()},gold)} end
    if mode=="daylight" then return H.Style.SWEEP end
    if not power and mode=="gradient" and H.Health and H.Health.GRADIENT then
        local stops={}
        for i,pair in ipairs(H.Health.GRADIENT) do stops[i]=pair[2] end
        return stops
    end
    if mode=="dark" then return {{.18,.18,.21}} end
    if mode=="class" then return {classColor(class)} end
    if mode=="classGradient" then return gradient(class,classColor(class)) end
    if mode=="type" then return {base} end
    if m.family=="plate" and not power and m.key=="" then return {shade(rose,.55),rose} end
    return gradient(power and resource or class,base)
end

local grain = {silk=true,glass=true,tube=true,brushed=true,grain=true,slant=true}
-- Daylight's masks put the angled edge in one quarter of the image.
-- Pin it to the edge of the sample so the angle follows the height and
-- stays the same on each layer of a gradient, even at full fill.
local function shape(p,start,side,glyph,x,y,w,h,angle)
    if not p.CreateMaskTexture or not H.Style.SlantImage or not H.Style.EndFromGlyph then return end
    local angled,flip=H.Style.EndFromGlyph(side,glyph)
    if not angled then return end
    p.nc=p.nc+1
    local mask=p.cuts[p.nc] or p:CreateMaskTexture()
    p.cuts[p.nc]=mask
    local cut=math.min(w*.25, math.max(1, h*(angle or .26)))
    mask:SetTexture(H.Style.SlantImage(false,side,flip,cut,p),"CLAMP","CLAMP")
    mask:ClearAllPoints()
    mask:SetPoint("TOPLEFT",p,"TOPLEFT",x+(side=="right" and w-4*cut or 0),-y)
    mask:SetSize(4*cut,h)
    local key=side=="right" and "cut" or "leftCut"
    for i=start,p.nt do
        local t=p.images[i]
        t:AddMaskTexture(mask)
        t[key]=mask
    end
end

local function bar(p,x,y,w,h,stops,pct,opts)
    opts=opts or {}
    local edge=opts.edge or 1
    local back=opts.back or {.095,.11,.145}
    local start=p.nt+1
    box(p,x-edge,y-edge,w+edge*2,h+edge*2,ink,1,-3)
    box(p,x,y,w,h,back,1,-2)
    local fx,fy=x,y
    local fw,fh=w*pct,h
    if opts.up then fy=y+(1-pct)*h fw,fh=w,h*pct
    elseif opts.reverse then fx=x+w-fw end
    if #stops==1 then box(p,fx,fy,fw,fh,stops[1],1,0)
    else
        for i=1,#stops-1 do
            local step=fw/(#stops-1)
            ramp(p,fx+(i-1)*step,fy,step+.14,fh,stops[i],stops[i+1],0)
        end
    end
    local key=opts.media
    if not key or key=="general" then key=api.GetSetting("general","barTexture") end
    if grain[key] then
        picture(p,media.."bar-"..key..".tga",fx,fy,fw,fh,white,.34,1)
    else
        box(p,fx,fy,fw,math.max(.8,fh*.13),white,.16,1)
        box(p,fx,fy+fh*.72,fw,fh*.28,ink,.2,1)
    end
    if opts.slant then shape(p,start,"right",opts.slant,x,y,w,h,opts.angle) end
    if opts.left then shape(p,start,"left",opts.left,x,y,w,h,opts.angle) end
end

local function pctText(format,amount,power,sign)
    local pct = math.floor(amount*100+.5)..(sign==false and "" or "%")
    local total = power and 100 or 2420
    local value = math.floor(amount*total+.5)
    if format=="value" or format=="full" then return tostring(value) end
    if format=="missing" then return "-"..(total-value) end
    if format=="valuemax" then return value.." / "..total end
    if format=="both" or format=="fullboth" or format=="percentboth" then return value.."  "..pct end
    return pct
end
local function background(m,k,base)
    local get=m.get
    local mode=get(k)
    if mode=="global" then
        local function read(field) return api.GetSetting("UnitFrames","colors.back"..field) end
        if read("Mode")=="custom" then return rgb(read("Color")) end
        return shade(base,number(read("Brightness"),.22,0,1))
    end
    if mode=="custom" then return rgb(get(k.."Color")) end
    if mode=="dim" then return shade(base,m.n(k.."Bright",.22,0,1)) end
end
local function unitBar(p,m,x,y,w,h,amount,cls,power)
    local get=m.get
    local stops=fill(m,power,cls)
    local k=power and "power" or "health"
    bar(p,x,y,w,h,stops,amount,{
        media=get("media."..k), reverse=get("reverseFill"), up=not power and get("fillVertical"),
        back=background(m,power and "backPower" or "backHealth",stops[1]),
        slant=get(power and "powerSlant" or "slant"), left=get(power and "powerSlantBoth" or "slantLeft"),
        angle=m.n(power and "powerLean" or "lean",.26,.05,1),
        edge=m.n("shell.borderPx",1,0,3),
    })
end
local function powerText(p,m,x,y,w,h,amount)
    if h<7 or not (m.get("showPowerText") or m.get("powerText")) then return end
    local v=pctText(m.get("powerFormat"),amount,true,m.get("powerPercentSign"))
    local pos=m.get("powerTextPos")
    local align=pos=="left" and "LEFT" or pos=="right" and "RIGHT" or "CENTER"
    text(p,x+3,y,w-6,h,v,math.min(p.big and 14 or 10,h*.87),white,align,m.get("media.powerFont"))
end
local function oneBar(p,m,amount)
    local power=m.slot=="power"
    local w=p.width*(p.big and .76 or .86)
    local h=math.min(p.height*.62,math.max(5,(power and m.n("powerHeight",10) or 24)*(p.big and 1.65 or .88)))
    local x,y=(p.width-w)/2,(p.height-h)/2
    local _,token=UnitClass("player")
    unitBar(p,m,x,y,w,h,amount,token or "MAGE",power)
    if power then
        powerText(p,m,x,y,w,h,amount)
    elseif m.get("showPercent")~=false and m.get("percent")~=false then
        local v=pctText(m.get("healthText") or m.get("healthFormat"),amount,false,m.get("percentSign"))
        text(p,x+6,y,w-12,h,v,p.big and 15 or 10,white,"RIGHT",m.get("media.healthFont"))
    end
end

local function portrait(p,x,y,size,cls)
    local path,l,r,t,b=H.Style.ClassIcon(cls)
    if path then
        local pic=picture(p,path,x,y,size,size,white,1,4)
        if l and r and t and b then pic:SetTexCoord(l,r,t,b) end
    end
end
local function unit(p,m,x,y,w,h,amount,idx,many,powerFill)
    local cls,name=classes[idx],people[idx]
    local get=m.get
    local plate=m.family=="plate"
    local enemy=m.key=="target" or m.key=="targettarget" or (plate and m.key=="")
    if not many and enemy then cls,name="ROGUE","Kestrel"
    elseif m.key=="player" then
        local _,token=UnitClass("player")
        cls=token or cls
    elseif m.key=="pet" or m.key=="pettarget" then cls,name="HUNTER","Ember" end
    local icon=get("portrait") and get("portrait")~="none" and not plate and get("portraitAt")~="free"
    local size=icon and math.min(h*1.06*m.n("portraitScale",1,.55,1.5),w*.24) or 0
    local pw=math.max(8,w-size*.84)
    local bx=x+(enemy and 0 or size*.84)
    local ph=math.max(1,math.min(h*.46,h*m.n("powerHeight",0)/m.height))
    if not get("powerHeight") then ph=0 end
    local hh=math.max(2,h-ph-1)
    unitBar(p,m,bx,y,pw,hh,amount,cls,false)
    if ph>0 then
        unitBar(p,m,bx,y+hh+1,pw,ph,powerFill or .62,cls,true)
        if p.big then powerText(p,m,bx,y+hh+1,pw,ph,powerFill or .62) end
    end
    if size>0 then portrait(p,enemy and x+w-size or x,y+(h-size)/2,size,cls) end
    if hh>=7 and pw>27 then
        local sz=math.min(p.big and 15 or 10,hh*.72)
        local ax=bx+3+(enemy and 0 or size*.17)
        local pad=size*.17+6
        local show=get("showName")~=false
        local showValue=get("showPercent")~=false and get("percent")~=false and (not many or p.big) and (pw>91 or not show)
        local space=pw-pad
        if show then
            local col=get("nameColor")=="class" and classColor(cls) or get("nameColor")=="custom" and rgb(get("nameCustom"),white) or white
            text(p,ax,y,space*(showValue and .56 or 1),hh,name,sz,col,showValue and "LEFT" or "CENTER",get("media.nameFont"))
        end
        if showValue then
            local v=pctText(get("healthText") or get("healthFormat"),amount,false,get("percentSign"))
            text(p,ax,y,space,hh,v,sz,white,"RIGHT",get("media.healthFont"))
        end
    end
end

-- Both samples use the current frame, dimensions, portrait and the same
-- fictional unit. Only paths present in the draft's child slot can differ.
function T.Context(p,doc,item,source,amount)
    local frame=doc and doc.index[item.family.."/"..item.key.."/whole"]
    local child=doc and doc.index[item.id]
    if not frame or not child or (item.slot~="power" and item.slot~="health") then return false end
    local ok,shown=pcall(function()
        local base=T.Model(frame,false)
        if item.slot=="power" and not base.get("powerHeight") then return false end
        local values={}
        for path,value in pairs(frame.values) do values[path]=value end
        for path in pairs(child.values) do
            if item.values[path]~=nil then values[path]=item.values[path] end
        end
        if source then
            for path,set in pairs(item.localize) do
                if child.values[path]~=nil and type(set)=="table" then
                    for k,v in pairs(set) do if child.values[k]~=nil then values[k]=v end end
                end
            end
        end
        local candidate=T.Model({key=item.key,family=item.family,slot="whole",values=values},false)
        local scale=math.min((p.width-30)/base.width,(p.height/2-32)/base.height,2)
        local w,h=base.width*scale,base.height*scale
        local power=item.slot=="power"
        T.Clear(p)
        box(p,13,p.height/2-1,p.width-26,1,cream,.18)
        for i,model in ipairs({base,candidate}) do
            local top=(i-1)*p.height/2
            text(p,10,top+1,p.width-20,19,i==1 and "My draft" or item.name,12,i==1 and cream or mint,"CENTER")
            unit(p,model,(p.width-w)/2,top+21+(p.height/2-21-h)/2,w,h,
                power and .72 or amount,1,false,power and amount or .62)
        end
        return true
    end)
    return ok and shown
end

local function frames(p,m,amount)
    local raid=m.key:match("^raid")
    local group=m.key:match("^party") or m.key=="arena" or raid
    local count=raid and (p.big and 20 or 15) or group and (p.big and 5 or 3) or 1
    local per=math.floor(m.n("perLine",5,1,10))
    local across=m.get("rows")
    local cols=across and per or math.ceil(count/per)
    cols=math.max(1,math.min(count,cols))
    local rows=math.ceil(count/cols)
    local gap=number(m.n("spacing",3)*(p.big and .8 or .4),3,1,p.big and 30 or 10)
    local gapX=across and gap or m.n("groupSpacing",3,1,12)
    local gapY=across and m.n("groupSpacing",3,1,12) or gap
    local w,h=m.width,m.height
    local totalW=cols*w+(cols-1)*gapX
    local totalH=rows*h+(rows-1)*gapY
    local scale=math.min((p.width-16)/totalW,(p.height-10)/totalH,p.big and 2 or 1.3)
    local x0,y0=(p.width-totalW*scale)/2,(p.height-totalH*scale)/2
    for i=0,count-1 do
        local col=across and i%cols or math.floor(i/rows)
        local row=across and math.floor(i/cols) or i%rows
        if m.get("growLeft") then col=cols-col-1 end
        if m.get("growUp") then row=rows-row-1 end
        local x,y=x0+col*(w+gapX)*scale,y0+row*(h+gapY)*scale
        local v=math.max(.14,math.min(1,amount+((i*7)%23)/100-(i%3)*.16))
        unit(p,m,x,y,w*scale,h*scale,v,i%5+1,group)
    end
end

local function cast(p,m,amount)
    local swing=m.key=="swing"
    local mode=swing and m.get("fill") or api.GetSetting("UnitFrames","casts.fill")
    local c=mode=="daylight" and H.Style.SWEEP or {shade(gold,.55),gold}
    if mode=="customGradient" then
        local function read(k) return swing and m.get(k) or api.GetSetting("UnitFrames","casts."..k) end
        c=custom(read,"customGradient",gold)
    end
    local scale=math.min((p.width-20)/m.width,(p.height-12)/m.height,p.big and 1.6 or 1)
    local w,h=m.width*scale,math.max(6,m.height*scale)
    local x,y=(p.width-w)/2,(p.height-h)/2
    if m.get("showIcon") then
        picture(p,media.."class/mage.tga",x,y,h,h)
        x,w=x+h+3,w-h-3
    end
    bar(p,x,y,w,h,c,amount,{media=m.get("media.bar"),reverse=m.get("reverseFill"),
        slant=m.get("slant"),left=m.get("slantLeft"),angle=m.n("lean",.26,.05,1)})
    if h>=7 and w>60 and (not swing or m.get("showText")~=false) then
        if m.get("spell.show")~=false then
            text(p,x+4,y,w*.7,h,swing and "Main hand" or "Frostbolt",m.n("spell.size",13,8,16)*(p.big and 1.2 or .78),white)
        end
        if m.get("time.show")~=false then text(p,x+1,y,w-6,h,("%.1f"):format((1-amount)*2.5),p.big and 14 or 9,white,"RIGHT") end
    end
end

local glyphs={"ui-heart","ui-meter-absorbs","ui-data-sp","ui-meter-avoidable","ui-meter-hps",
    "ui-section-buffs","ui-data-crit","ui-micro-spellbook","ui-meter-damage","ui-disenchant","ui-meter-healing","ui-meter-tank"}
local paints={rose,blue,gold,{.69,.42,1},mint,{.28,.8,.87}}
local function symbol(p,x,y,size,i,time)
    local c=paints[(i-1)%#paints+1]
    local glyph=glyphs[(i-1)%#glyphs+1]
    box(p,x-1,y-1,size+2,size+2,ink,1,-2)
    ramp(p,x,y,size,size,shade(c,.25),shade(c,.79),-1,true)
    picture(p,media..glyph..".png",x+size*.1,y+size*.1,size*.8,size*.8,white,.97)
    if time and size>=20 then
        text(p,x,y+size*.55,size-1,size*.4,tostring((i*7)%23+1),math.min(11,size/3),white,"RIGHT")
    end
end
-- Daylight stores party and raid auras under buffs.* and debuffs.*.
-- Other units have buffSize, debuffSize, etc. Zero per row means automatic.
local function auraLine(m,debuff)
    local k=debuff and "debuff" or "buff"
    local nested=m.get(k.."s.size")~=nil
    local function field(suffix)
        if nested then return m.get(k.."s."..suffix:sub(1,1):lower()..suffix:sub(2)) end
        return m.get(k..suffix)
    end
    local max=field("Max") or m.get(debuff and "maxDebuffs" or "maxBuffs")
    local count=math.floor(number(max,debuff and 3 or 6,1,debuff and 5 or 8))
    local columns=math.floor(number(field("PerRow"),0,0,count))
    if columns==0 then columns=count end
    local size=number(field("Size"),debuff and 26 or 18,6,96)
    local gap=number(field("Spacing"),3,0,18)
    local rows=math.ceil(count/columns)
    local visible=field("Show")~=false and max~=0
    return {size=size,columns=columns,count=count,step=size+gap,timers=field("Timers"),gap=gap,
        left=field("Grow")=="left",visible=visible,width=columns*size+(columns-1)*gap,
        height=rows*size+(rows-1)*gap}
end
local function auras(p,m)
    local buff,debuff=auraLine(m,false),auraLine(m,true)
    local width=math.max(buff.visible and buff.width or 0,debuff.visible and debuff.width or 0)
    if width==0 then
        text(p,0,0,p.width,p.height,"Auras hidden",11,cream,"CENTER")
        return
    end
    local height=(buff.visible and buff.height or 0)+(debuff.visible and debuff.height or 0)
        +(buff.visible and debuff.visible and 5 or 0)
    local scale=math.min((p.width-14)/width,(p.height-10)/height,p.big and 1.9 or 1.1)
    local y=(p.height-height*scale)/2
    for k,line in ipairs({buff,debuff}) do
        if line.visible then
            local x=(p.width-line.width*scale)/2
            for i=0,line.count-1 do
                local col,row=i%line.columns,math.floor(i/line.columns)
                if line.left then col=line.columns-col-1 end
                symbol(p,x+col*line.step*scale,y+row*line.step*scale,line.size*scale,
                    i+(k==1 and 1 or 7),line.timers)
            end
            y=y+(line.height+5)*scale
        end
    end
end

local function icons(p,m)
    if m.slot=="auras" then return auras(p,m) end
    local action=m.family=="bar"
    local totems=m.key=="totems"
    local size=m.n("size",m.n("iconSize",26,6,96),6,96)
    if totems then size=m.n("totemTimersSize",100,20,250)*.28 end
    local gap=action and m.n("pad",2,-.3*size,20) or m.n(totems and "totemTimersGap" or "spacing",3,0,16)
    local n=action and m.n("icons",12,1,16) or (totems and 4 or 8)
    if m.key=="procs" then n=3 end
    local cols=action and math.ceil(n/m.n("rows",1,1,16)) or m.n("columns",8,1,12)
    if action and m.get("vertical") then cols=math.ceil(n/cols) end
    cols=math.min(cols,n)
    local rows=math.ceil(n/cols)
    local w,h=cols*size+(cols-1)*gap,rows*size+(rows-1)*gap
    local sc=math.min((p.width-14)/w,(p.height-10)/h,p.big and 1.8 or 1)
    local x0,y0=(p.width-w*sc)/2,(p.height-h*sc)/2
    for i=0,n-1 do
        local col,row=i%cols,math.floor(i/cols)
        if m.get("growLeft") then col=cols-col-1 end
        symbol(p,x0+col*(size+gap)*sc,y0+row*(size+gap)*sc,size*sc,i+1,m.get("showTimers") or totems)
    end
end

local function micro(p,m)
    local items={"character","spellbook","talents","achievements","quests","guild","finder","collections","menu"}
    local size=m.n("microIconSize",18,8,48)
    local gap=m.n("microGap",3,0,18)
    local width=size*#items+gap*(#items-1)
    local sc=math.min((p.width-12)/width,(p.height-6)/size,p.big and 1.65 or 1)
    local x,y=(p.width-width*sc)/2,(p.height-size*sc)/2
    for i,key in ipairs(items) do
        local mode=m.get("microIconColor")
        local c=mode=="custom" and rgb(m.get("microIconCustom"),cream)
            or mode=="accent" and rgb({api.Accent()},gold) or rgb(m.get("microColors."..key),cream)
        picture(p,media.."ui-micro-"..key..".png",x+(i-1)*(size+gap)*sc,y,size*sc,size*sc,c,
            m.n("microRestAlpha",1,.1,1))
    end
end

local function resources(p,m,amount)
    local w=p.width*.82
    local h=math.min(p.height*.37,math.max(7,m.n("height",14)*(p.big and 1.5 or .87)))
    if m.key=="combo" then
        local size=m.n("size",14,6,60)
        local gap=m.n("gap",3,0,16)
        local total=5*size+4*gap
        local sc=math.min(w/total,p.big and 2.3 or 1.25,(p.height-8)/size)
        if m.get("height")==0 then h=size*sc end
        local c=amount==1 and rgb(m.get("fullColor"),gold) or rgb(m.get("color"),rose)
        for i=1,5 do
            local x=(p.width-total*sc)/2+(i-1)*(size+gap)*sc
            local lit=i<=math.floor(amount*5+.5)
            local colorA=lit and c or shade(c,.18)
            bar(p,x,(p.height-h)/2,size*sc,h,{colorA},1,{media=m.get("media.bar")})
        end
        return
    end
    if m.key=="druid" then
        local gap=m.n("spacing",2,1,10)
        h=math.min(h,(p.height-2*gap-6)/3)
        for i,key in ipairs({"mana","energy","rage"}) do
            local c=rgb(m.get("colors."..key),paints[i])
            local y=(p.height-h)/2+(i-2)*(h+gap)
            bar(p,(p.width-w)/2,y,w,h,{shade(c,.63),c},amount*(1-(i-1)*.23),{media=m.get("media.bar")})
            if h>9 then text(p,0,y,p.width,h,math.floor(amount*(1-(i-1)*.23)*100).."%",m.n("textSize",10),white,"CENTER",m.get("media.font")) end
        end
        return
    end
    local c=m.key=="xp" and {.6,.42,.96} or mint
    if m.get("color")=="accent" then c=rgb({api.Accent()},gold) end
    bar(p,(p.width-w)/2,(p.height-h)/2,w,h,{shade(c,.46),c},amount,{media=m.global("media."..m.key)})
    if p.big then text(p,0,(p.height-h)/2,p.width,h,math.floor(amount*100+.5).."%",m.n("textSize",10)*1.4,white,"CENTER") end
end
local function meter(p,m,amount)
    local gap=m.n("rowGap",2,0,10)
    local h=m.n("rowHeight",19,6,60)
    local w=m.width
    local sc=math.min((p.width-16)/w,(p.height-10)/(5*h+4*gap),p.big and 1.7 or 1)
    w,h,gap=w*sc,h*sc,gap*sc
    local x,y=(p.width-w)/2,(p.height-5*h-4*gap)/2
    for i=1,5 do
        local c=classColor(classes[i])
        local bars=m.get("gradient")==false and {c} or gradient(classes[i],c)
        if m.get("barColor")=="custom" then bars={rgb(m.get("barCustom"),c)} end
        if m.get("barColor")=="customGradient" then bars=custom(m.get,"barGradient",c) end
        if m.get("barColor")=="accent" then bars={rgb({api.Accent()},gold)} end
        local pct=math.min(1,amount+.23)*(1-(i-1)*.155)
        bar(p,x,y,w,h,bars,pct,{media=m.get("media.bar"),slant=m.get("angled"),angle=m.n("slant",.35,.05,1)})
        if h>=7 then
            local size=math.min(h*.75,m.n("textSize",11)*sc)
            local nameC=m.get("nameColorBy")=="custom" and rgb(m.get("nameColor"),white) or white
            text(p,x+3,y,w*.62,h,people[i],size,nameC)
            local v=m.key=="threat" and ("%.0f%%"):format(100*pct) or ("%.1fk"):format(95*pct)
            text(p,x+1,y,w-7,h,v,size,white,"RIGHT")
        end
        y=y+h+gap
    end
end

local function map(p,m)
    local size=math.min(p.width-10,p.height-10,m.n("size",182)*1.24)
    local x,y=(p.width-size)/2,(p.height-size)/2
    if m.get("shape")=="round" or m.get("shape")=="circle" then
        picture(p,media.."ui-round.png",x,y,size,size,{.14,.24,.24},1,-2)
        picture(p,media.."map-ring.png",x,y,size,size,cream)
    else
        box(p,x-1,y-1,size+2,size+2,cream,.6,-3)
        ramp(p,x,y,size,size,{.11,.24,.22},{.09,.15,.21},-1,true)
    end
    picture(p,media.."waypoint-arrow.png",x+size*.36,y+size*.35,size*.28,size*.28,gold)
    picture(p,media.."mappin-flight.png",x+size*.17,y+size*.23,size*.15,size*.15)
    picture(p,media.."mappin-dungeon.png",x+size*.68,y+size*.64,size*.14,size*.14)
    if p.big then
        text(p,x,y+size*.09,size,22,"Stonebridge",m.n("location.textSize",12,8,16),rgb(m.get("location.color"),white),"CENTER")
        local time=m.get("clock.twentyFour")==false and "6:24 PM" or "18:24"
        text(p,x,y+size*.78,size,22,time,m.n("clock.textSize",12,8,16),rgb(m.get("clock.color"),cream),"CENTER")
    end
end

local function flight(p,m,amount)
    local w=math.min(p.width-16,m.n("flightWidth",320,90,900)*(p.big and 1.2 or 1))
    local x,y=(p.width-w)/2,p.height/2
    local scale=math.min(w/255,p.big and 1.1 or .73)
    local font=m.get("flightFont")
    local size=m.n("flightNameSize",20,10,34)*scale
    if w>95 then
        text(p,x,y-size-8,w,size+5,"Stonebridge",size,cream,"CENTER",font)
        text(p,x,y+5,w,21,"Time remaining",m.n("flightTextSize",12,9,20)*scale,white,"LEFT",font)
    end
    bar(p,x,y,w,3,{shade(gold,.4),gold},amount)
    local s=25*scale
    picture(p,media.."mappin-flight.png",x+w*amount-s/2,y-s/2,s,s,white)
    text(p,x,y+5,w,21,"0:37",m.n("flightTimeSize",15,9,22)*scale,gold,"RIGHT",font)
end

local function battleground(p,m)
    local width=m.n("bgSideWidth",240,36,900)
    local sc=math.min((p.width-22)/(2*width+10),p.big and 1 or .8)
    local w=width*sc
    local h=m.n("bgSideHeight",24,10,50)*sc
    local y=(p.height-h)/2
    local textSize=m.n("bgTextSize",12,8,21)*sc
    for i,c in ipairs({blue,rose}) do
        local x=(p.width/2)+(i==1 and -w-3 or 3)
        bar(p,x,y,w,h,{shade(c,.45),c},i==1 and .8 or .54,{reverse=i==1})
        if h>6 then text(p,x,y,w,h,i==1 and "1,200" or "810",textSize,white,"CENTER") end
    end
    local cw,ch=m.n("bgChipWidth",46,16,96),m.n("bgChipHeight",32,12,60)
    local s=math.min(p.big and 1 or .58,(p.width-20)/(cw*5+16),math.max(.15,(p.height-y-h-6)/ch))
    for i,c in ipairs({blue,blue,cream,rose,blue}) do
        local x=(p.width-cw*s)/2+(i-3)*(cw+4)*s
        local top=y+h+5
        box(p,x,top,cw*s,ch*s,shade(c,.33))
        if cw*s>16 then text(p,x,top,cw*s,ch*s,tostring(i),m.n("bgChipTextSize",10)*s,c,"CENTER") end
    end
    text(p,0,y-24,p.width,21,"4:28",math.min(18,m.n("bgCountSize",22)*sc),white,"CENTER")
end

local function data(p,m)
    local band=m.key=="databar"
    local w=math.min(p.width-14,band and 425 or 265)
    local h=math.min(p.height*.8,m.n("height",26,10,60)*(p.big and 1.18 or 1))
    local y=(p.height-h)/2
    local c=m.get("numberColor")=="custom" and rgb(m.get("numberCustom"),gold) or rgb({api.Accent()},gold)
    if band then box(p,(p.width-w)/2,y,w,h,ink,m.n("frameStyle.windowAlpha",.86,0,1)) end
    local count=w<122 and 1 or band and 4 or 3
    local step=w/count
    local size=math.min(h*.5,step*.23,m.n("textSize",11,7,23)*(p.big and 1.3 or 1))
    for i,key in ipairs({"time","guild","friends","system"}) do
        if i>count then break end
        local x=(p.width-w)/2+(i-1)*step+step*.12
        picture(p,media.."ui-data-"..key..".png",x,y+(h-size)/2,size,size,cream)
        text(p,x+size+3,y,step-size-5,h,({"18:24","8","12","61"})[i],size,c,"LEFT",m.global("media.font"))
    end
end

local function panel(p,m,amount)
    local quest=m.key=="quests"
    local chat=m.key=="chat" or m.key=="chatSide"
    local zone=m.key=="zone"
    local w=m.n("sideWidth",m.n("width",282,64,680),64,680)
    local height=m.n("sideHeight",m.n("height",quest and 153 or 112,36,320),36,320)
    local sc=math.min((p.width-16)/w,(p.height-12)/height,p.big and 1.4 or 1)
    w,height=w*sc,height*sc
    local x,y=(p.width-w)/2,(p.height-height)/2
    if zone then
        local c=m.get("zoneTitleColor")=="custom" and rgb(m.get("zoneTitleColorCustom"),gold) or rgb({api.Accent()},gold)
        local sub=m.get("zoneTitleSubColor")=="custom" and rgb(m.get("zoneTitleSubColorCustom"),cream) or cream
        local scale=math.min(1,p.width/186)
        text(p,2,p.height/2-30,p.width-4,30,"Stonebridge",m.n("zoneTitleNameSize",21,10,26)*scale,c,"CENTER",m.get("zoneTitleFont"))
        box(p,p.width*.23,p.height/2+1,p.width*.54,1,c,.55)
        text(p,2,p.height/2+4,p.width-4,18,"Silverwood",m.n("zoneTitleSubSize",12,8,18)*scale,sub,"CENTER")
        return
    end
    local opacity=m.n("frameStyle.windowAlpha",.85,0,1)
    local edge=m.n("frameStyle.borderPx",1,0,5)*sc
    local border=m.get("frameStyle.borderColor")=="custom" and rgb(m.get("frameStyle.borderCustom"),cream) or cream
    box(p,x-edge,y-edge,w+edge*2,height+edge*2,border,m.n("frameStyle.borderAlpha",1,0,1)*.4,-3)
    box(p,x,y,w,height,ink,math.max(.3,opacity),-2)
    local labels,colors
    if chat then
        labels=m.key=="chatSide" and {"Guild    Whispers","[Lyra]   Hi!","[Mira]   Welcome!","[Rook]   Hello!"}
            or {"General    Party","[Mira]   Ready?","[Aster]   On my way!","[Rook]   Right behind you."}
        colors={cream,blue,mint,blue}
    elseif quest then
        labels={"Quests","A long road home","   Cross the old bridge","   4 / 6 supplies"}
        colors={rgb(m.get("colors.header"),gold),rgb(m.get("colors.title"),white),rgb(m.get("colors.objective"),cream),mint}
    else
        labels={"Stonebridge","Time     18:24","Guild     8 online","Friends    4 online"}
        colors={cream,gold,mint,blue}
    end
    local lh=math.min(height/4.6,(m.n("lineSpacing",0,0,12)+17)*math.max(sc,.65))
    if lh>=6 then
        for i,v in ipairs(labels) do
            local sz=quest and m.n(i==1 and "sizes.header" or i==2 and "sizes.title" or "sizes.objective",12) or m.n("textSize",12)
            text(p,x+6,y+height*.05+(i-1)*lh,w-12,lh,v,math.min(lh,sz*math.max(.67,sc)),colors[i],"LEFT",m.get("media.font"))
        end
    else
        for i=1,4 do box(p,x+4,y+i*height/5,w*(i==2 and .49 or .7),1.6,colors[i]) end
    end
    if quest then bar(p,x+5,y+height*.93,w-10,2,{gold},amount) end
end
local function draw(p,m,amount)
    T.Clear(p)
    if m.group=="frames" then frames(p,m,amount)
    elseif m.group=="power" or m.group=="health" then oneBar(p,m,amount)
    elseif m.group=="cast" then cast(p,m,amount)
    elseif m.group=="auras" or m.family=="bar" or m.key=="bags" then icons(p,m)
    elseif m.key=="micro" then micro(p,m)
    elseif m.family=="meter" then meter(p,m,amount)
    elseif m.key=="map" then map(p,m)
    elseif m.key=="flight" then flight(p,m,amount)
    elseif m.key=="bg" then battleground(p,m)
    elseif m.key=="data" or m.key=="databar" then data(p,m)
    elseif m.group=="bars" then resources(p,m,amount)
    else panel(p,m,amount) end
end

-- A damaged or newer Collection entry can never fail the whole page.
function T.Paint(p,item,source,amount)
    local ok=pcall(function()
        local m = T.Model(item,source)
        draw(p,m,amount or .72)
    end)
    if not ok then
        T.Clear(p)
        text(p,4,0,p.width-8,p.height,"Preview unavailable",11,cream,"CENTER")
    end
    return ok
end

-- Caption facts are the actual stored dimensions. Samples above are fitted
-- to the available rectangle and use stand-in names, classes and resources.
local function title(v,default)
    if type(v)~="string" or #v>46 or v:find("[|%c]") then return default end
    local words=v:gsub("(%l)(%u)","%1 %2"):lower()
    return (words:gsub("^%l",string.upper))
end
local function px(n) return n and n.." px" or nil end
function T.Facts(item,source)
    local m=T.Model(item,source)
    local facts={}
    local function fact(label,value)
        if value and #facts<4 then facts[#facts+1]={label,value} end
    end
    local n,get=m.n,m.get
    local function dim(name)
        local w,h=n("width"),n("height")
        if m.key=="druid" and w==0 then
            fact("Width","Automatic")
            fact("Height",px(h))
        elseif w and h then fact(name,w.." x "..h.." px")
        else fact("Width",px(w)) fact("Height",px(h)) end
    end
    local function theme(isPower)
        local k=isPower and "colorPower" or "colorHealth"
        local colorMode=get(k) or get(isPower and "powerColor" or "healthColor")
        local name=title(colorMode)
        if colorMode=="global" then name="My theme"
        elseif colorMode=="customGradient" then
            local count=n(k.."Gradient.count") or n((isPower and "power" or "health").."Gradient.count")
            if count then name=count.."-stop gradient" end
        end
        fact("Fill",name)
        local mediaKey=get(isPower and "media.power" or "media.health")
        fact("Texture",mediaKey=="general" and "My theme" or title(mediaKey))
    end
    if m.group=="frames" then
        dim("Frame")
        fact("Spacing",px(n("spacing")))
        theme(false)
        fact("Portrait",title(get("portrait")))
    elseif m.group=="power" then
        fact("Height",px(n("powerHeight")))
        theme(true)
        if get("showPowerText")~=nil then fact("Text",get("showPowerText") and title(get("powerFormat"),"On") or "Off") end
    elseif m.group=="health" then
        theme(false)
        fact("Text",title(get("healthText") or get("healthFormat")))
    elseif m.group=="cast" then
        dim("Bar")
        fact("Texture",title(get("media.bar")))
        fact("Text",px(n("spell.size") or n("textSize")))
    elseif m.group=="auras" then
        fact("Icons",px(n("iconSize") or n("size")))
        fact("Buffs",px(n("buffSize") or n("buffs.size")))
        fact("Debuffs",px(n("debuffSize") or n("debuffs.size")))
        fact("Spacing",px(n("spacing") or n("buffSpacing") or n("buffs.spacing") or n("totemTimersGap")))
        fact("Columns",n("columns"))
        fact("Timer",px(n("totemTimersTimeSize")))
        if n("alpha") then fact("Opacity",math.floor(n("alpha")*100+.5).."%") end
    elseif m.key=="micro" then
        fact("Icons",px(n("microIconSize")))
        fact("Gap",px(n("microGap")))
        fact("Color",title(get("microIconColor")))
    elseif m.key=="combo" then
        fact("Size",px(n("size")))
        fact("Gap",px(n("gap")))
        fact("Height",get("height")==0 and "Auto" or px(n("height")))
    elseif m.family=="bar" then
        fact("Buttons",n("icons"))
        fact("Rows",n("rows"))
        fact("Size",px(n("size")))
        fact("Gap",px(n("pad")))
    elseif m.family=="meter" then
        dim("Window")
        fact("Rows",px(n("rowHeight")))
        fact("Text",px(n("textSize")))
    elseif m.key=="map" then
        fact("Size",px(n("size")))
        fact("Shape",title(get("shape")))
        fact("Location",px(n("location.textSize")))
        fact("Clock",px(n("clock.textSize")))
    elseif m.key=="flight" then
        fact("Width",px(n("flightWidth")))
        fact("Name",px(n("flightNameSize")))
        fact("Text",px(n("flightTextSize")))
        fact("Timer",px(n("flightTimeSize")))
    elseif m.key=="bg" then
        fact("Bar width",px(n("bgSideWidth")))
        fact("Bar height",px(n("bgSideHeight")))
        fact("Text",px(n("bgTextSize")))
        fact("Timer",px(n("bgCountSize")))
    elseif m.key=="zone" then
        fact("Name",px(n("zoneTitleNameSize")))
        fact("Subtitle",px(n("zoneTitleSubSize")))
        fact("Color",title(get("zoneTitleColor")))
        fact("Font",title(get("zoneTitleFont")))
    elseif m.key=="chatSide" then
        fact("Width",px(n("sideWidth")))
        fact("Height",px(n("sideHeight")))
    elseif m.key=="data" or m.key=="databar" then
        fact("Height",px(n("height")))
        fact("Text",px(n("textSize")))
        fact("Numbers",title(get("numberColor")))
    elseif m.key=="panel" then
        fact("Border",title(get("frameStyle.borderColor")))
        fact("Thickness",px(n("frameStyle.borderPx")))
        fact("Corners",px(n("frameStyle.cornerPx")))
        fact("Background",title(get("frameStyle.windowTint")))
    else
        dim("Size")
        fact("Icon",px(n("size")))
        fact("Text",px(n("textSize") or n("sizes.title") or n("inputSize")))
        fact("Gap",px(n("gap") or n("rowGap") or n("spacing")))
    end
    if #facts==0 then
        local total=0
        for _ in pairs(item.values) do total=total+1 end
        fact("Settings",total)
    end
    return facts
end
