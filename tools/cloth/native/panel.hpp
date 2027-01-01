// Per-sleeve constrained material. No engine-private symbols or retained script pointers.
// Included in sleeve.cpp inside the extension's anonymous namespace.
class SleevePanel : public RefCounted {
    GDCLASS(SleevePanel, RefCounted)
    using V = Vector3;
    using Floats = PackedFloat32Array;
    using Indices = PackedInt32Array;
    static constexpr int N = 330;
    struct Link { int a,b; float rest,folded; };
    struct Face { int a,b,c; float limit; };
    struct Neighbor { int id; float limit; };
    std::vector<Link> edges, bends, gaps;
    std::vector<Face> faces;
    std::vector<Vector4i> hinges;
    std::vector<Neighbor> neighbors[N];
    int first=0, end=0, side=0;
    float mass[N]{}, reach[N]{}, weight[N]{}, offsets[N]{};
    int anchor[N]{};
    bool ready=false, configured=false, predicted=false, reconcile=false;
    int64_t steps=0;
    V origin[N], travel;
    float retention=0;
    V blade[11], normals[N], planes[N], contact[N];
    float radii[11]{};
    PackedVector2Array arm_taper;
    Floats crown_contact, crown_flex;
    float free_fold=1.f;

    float arm_radius(int segment,float t) const {
        Vector2 ends=arm_taper[segment];
        return ends.x+(ends.y-ends.x)*t;
    }
    bool free_point(int i) const {
        return mass[i] && weight[i]<.18f && std::find(rim.begin(),rim.end(),i)==rim.end();
    }
    float upper_radius(float t) const { return .052f-.009f*t; }
    float crown_blend(int i) const { return crown_contact.is_empty()?0.f:crown_contact[i]; }
    V arm_outside(V p,V a,V b,int segment,int site) const {
        float share=segment==0?crown_blend(site):0.f;
        if(arm_taper.is_empty() && share==0.f) return outside(p,a,b,segment==0?.060f:.047f);
        V axis=b-a;
        float t=std::clamp((p-a).dot(axis)/std::max(1.e-9f,axis.length_squared()),0.f,1.f);
        V d=p-a-axis*t;
        float n=d.length(), r=arm_taper.is_empty()?.060f+(upper_radius(t)-.060f)*share:arm_radius(segment,t);
        return n>=r || n<1.e-5f?p:p+d*((r-n)/n);
    }
    bool valid(int i) const { return i>=first && i<end; }
    bool links(const Points &src, std::vector<Link> &out, const Floats &lower={}) {
        for(int i=0;i<src.size();i++) {
            V e=src[i];
            if(!e.is_finite() || e.x<first || e.x>=end || e.y<first || e.y>=end ||
               e.x!=int(e.x) || e.y!=int(e.y) || e.z<=0) return false;
            out.push_back({int(e.x),int(e.y),e.z,lower.is_empty()?e.z:lower[i]});
        }
        return true;
    }
    static V axis_point(V p,V a,V b) {
        JPH::uint32 set;
        auto d=JPH::ClosestPoint::GetClosestPointOnLine(vec(a-p),vec(b-p),set);
        return p+V(d.GetX(),d.GetY(),d.GetZ());
    }
    static V outside(V p,V a,V b,float radius) {
        V c=axis_point(p,a,b), d=p-c;
        float l=d.length();
        return l>=radius || l<1e-5f?p:c+d*(radius/l);
    }
    // Same ten tapered sections and broad phase as avatar/aoi.gd.
    V saya(V p) const {
        if(p.x<.02f || p.x>.38f || p.y<.70f || p.y>1.24f || p.z>.43f || p.z<-.78f) return {};
        V best;
        float depth=0;
        for(int i=0;i<10;i++) {
            V a=blade[i], b=blade[i+1];
            if(p.z>a.z+.055f || p.z<b.z-.055f) continue;
            V axis=b-a;
            float t=std::clamp((p-a).dot(axis)/std::max(axis.length_squared(),1e-10f),0.f,1.f);
            V delta=p-(a+axis*t);
            float r=i==2?.038f:radii[i]+(radii[i+1]-radii[i])*t;
            float gap=r+.012f-delta.length();
            if(gap<=depth) continue;
            depth=gap;
            if(delta.is_zero_approx()) delta=V(1,0,0);
            best=delta.normalized()*std::min(gap*.65f,.012f);
        }
        return best;
    }
    void project(V *x,V *old,const Link &e,float gain,bool cap=false) {
        int a=e.a,b=e.b;
        float m=mass[a]+mass[b];
        if(!m) return;
        V d=x[b]-x[a];
        float len2=d.length_squared();
        float bound=cap?e.rest*1.022f+.00055f:e.rest;
        if(len2<=bound*bound) {
            if(cap || len2>=e.folded*e.folded) return;
            bound=e.folded;
        }
        if(len2<1e-8f) return;
        V correction=d*(gain*(1.-bound/double(d.length()))/m);
        V da=correction*mass[a], db=correction*mass[b];
        x[a]+=da; x[b]-=db;
        if(cap) { old[a]+=da*.78f; old[b]-=db*.78f; }
    }
    void area(V *x,V *old) {
        for(auto f:faces) {
            V ab=x[f.b]-x[f.a],ac=x[f.c]-x[f.a],n=ab.cross(ac);
            if(n.length_squared()<=f.limit*f.limit) continue;
            float length=n.length();
            n/=length;
            V b=ac.cross(n),c=n.cross(ab),a=-b-c;
            double den=double(a.length_squared())*mass[f.a]+double(b.length_squared())*mass[f.b]+double(c.length_squared())*mass[f.c];
            if(den<1e-9) continue;
            auto move=[&](int i,V g) {
                V shift=g*((length-f.limit)*mass[i]/den);
                x[i]-=shift; old[i]-=shift;
            };
            move(f.a,a);move(f.b,b);move(f.c,c);
        }
    }
    // Ordered cuff boundary, with opposite winding on the mirrored pattern.
    // Only mobile rim endpoints can react. No ties across the pocket.
    std::vector<int> rim;
    void opening(V *x,V *old,const V *limb) {
        if(rim.empty()) return;
        V axis=(limb[2]-limb[1]).normalized();
        V winding=side ? -axis : axis;
        for(size_t j=0;j<rim.size();++j) {
            int a=rim[j], b=rim[(j+1)%rim.size()];
            if(!mass[a] && !mass[b]) continue;
            V u=(x[a]-limb[2]).slide(axis), v=(x[b]-limb[2]).slide(axis);
            V chord=v-u;
            float length=chord.length();
            if(length<1.e-6f) continue;
            // Signed distance to the supporting line at the projected wrist.
            // Limit to segments that actually approach the capsule.
            float t=-u.dot(chord)/(length*length);
            if((u+chord*std::clamp(t,0.f,1.f)).length_squared()>.055f*.055f) continue;
            constexpr float clearance=.037f;
            float error=clearance*length-u.cross(v).dot(winding);
            if(error<=0) continue;
            V along=chord*(clearance/length);
            V ga=v.cross(winding)+along, gb=winding.cross(u)-along;
            float den=mass[a]*ga.length_squared()+mass[b]*gb.length_squared();
            if(den<1.e-9f) continue;
            auto move=[&](int i,V gradient) {
                V d=(gradient*(.6f*error*mass[i]/den)).limit_length(.006f);
                x[i]+=d;old[i]+=d;
            };
            move(a,ga);move(b,gb);
        }
    }
    // Sample the moving forearm and palm spines against actual triangles.
    // Retain one material witness per triangle and segment, never a tie.
    struct Witness { int id[3]; V bary, normal; float plane; };
    std::vector<Witness> active;
    // Shoulder, elbow, wrist, middle, index, little finger and thumb.
    static constexpr int PalmCount=7;
    V limb_start[PalmCount];
    bool sweep=false;
    void candidates(const V *x,const V *limb) {
        active.clear();
        for(int part=1;part<PalmCount-1;part++) {
            int base=std::min(part,2);
            int divisions=part==1?11:6;
            V a=limb[base], b=limb[part+1];
            V low=a.min(b).min(limb_start[base]).min(limb_start[part+1]);
            V high=a.max(b).max(limb_start[base]).max(limb_start[part+1]);
            // Tapered envelope samples. Midstep and end are broad time
            // samples, not an exact time-of-impact search on a rotating face.
            struct Sample { V before, now, mid; float radius; };
            Sample line[12];
            for(int j=0;j<=divisions;j++) {
                float t=float(j)/divisions;
                V now=a.lerp(b,t), before=limb_start[base].lerp(limb_start[part+1],t);
                float radius=part==1?(arm_taper.is_empty()?.052f-.010f*t:arm_radius(1,t)+.005f):part==2?.042f-.014f*t:.026f-.010f*t;
                line[j]={before,now,before.lerp(now,.5f),radius};
            }
            for(auto f:faces) {
                int ids[]={f.a,f.b,f.c};
                V l=x[f.a].min(x[f.b]).min(x[f.c]).min(origin[f.a]).min(origin[f.b]).min(origin[f.c]);
                V h=x[f.a].max(x[f.b]).max(x[f.c]).max(origin[f.a]).max(origin[f.b]).max(origin[f.c]);
                V gap=(l-high).max(low-h);
                if(gap[gap.max_axis_index()]>.065f) continue;
                float worst=.0001f;
                Witness best{};
                for(int j=0;j<=divisions;j++) {
                    auto &sample=line[j];
                    V now=sample.now,before=sample.before;
                    float r=sample.radius;
                    for(float u:{.5f,1.f}) {
                        V center=u==.5f?sample.mid:now;
                        if(center.distance_squared_to(center.clamp(l,h))>r*r+1.e-8f) continue;
                        JPH::Vec3 p[3];
                        for(int k=0;k<3;k++) p[k]=vec(origin[ids[k]].lerp(x[ids[k]],u)-center);
                        JPH::uint32 feature;
                        auto q=JPH::ClosestPoint::GetClosestPointOnTriangle(p[0],p[1],p[2],feature);
                        if(q.LengthSq()>=r*r) continue;
                        V w;
                        if(!JPH::ClosestPoint::GetBaryCentricCoordinates(p[0]-q,p[1]-q,p[2]-q,w.x,w.y,w.z)) continue;
                        w=w.clamp(V(),V(1,1,1));
                        float sum=w.x+w.y+w.z;
                        if(!(sum>.9f)) continue;
                        w/=sum;
                        V start=-before, end=-now;
                        for(int k=0;k<3;k++) {
                            start+=origin[ids[k]]*w[k]; end+=x[ids[k]]*w[k];
                        }
                        // First encounter of this interpolated point with
                        // the moving sphere. Keep its incoming contact side.
                        V d=end-start;
                        float aa=d.length_squared(), ab=start.dot(d), cc=start.length_squared()-r*r;
                        float disc=ab*ab-aa*cc;
                        float hit=cc>0 && aa>1.e-10f ? std::clamp((-ab-std::sqrt(std::max(0.f,disc)))/aa,0.f,u) : 0;
                        V n=start+d*hit;
                        if(n.length_squared()<1.e-8f) continue;
                        n.normalize();
                        float error=r-end.dot(n);
                        if(error>worst) {
                            worst=error;
                            best={{f.a,f.b,f.c},w,n,r+now.dot(n)};
                        }
                    }
                }
                if(worst>.0001f) active.push_back(best);
            }
        }
    }
    void project_faces(V *x,V *old) {
        for(auto &hit:active) {
            float den=0,err=hit.plane;
            for(int j=0;j<3;j++) {
                int i=hit.id[j];
                den+=mass[i]*hit.bary[j]*hit.bary[j];
                err-=hit.normal.dot(x[i])*hit.bary[j];
            }
            if(err<=0 || den<.001f) continue;
            for(int j=0;j<3;j++) {
                int i=hit.id[j];
                V delta=hit.normal*std::min(.0035f,.55f*err*mass[i]*hit.bary[j]/den);
                x[i]+=delta;old[i]+=delta;
            }
        }
    }
    void patch(V *x,V *old,const V *limb) {
        for(int i=first;i<end;i++) offsets[i]=contact[i].dot(x[i]);
        for(int k=0;k<8;k++) {
            if(k==0 || k==3) area(x,old);
            opening(x,old,limb);
            if(sweep) project_faces(x,old);
            for(int i=first;i<end;i++) if(mass[i]) {
                V n=contact[i], step=n*std::max(0.f,offsets[i]-n.dot(x[i]))*.53f;
                V arm=x[i]+step-x[anchor[i]];
                if(arm.length_squared()>reach[i]*reach[i]) step+=(arm.limit_length(reach[i])-arm)*.87f;
                x[i]+=step;old[i]+=step;
            }
            for(size_t j=0;j<edges.size();j++) project(x,old,edges[k%2?edges.size()-1-j:j],1,true);
        }
    }
    void collide(V *x,V *old,const V *limb, const Transform3D &belt,const Transform3D &inv,const float *skirt) {
        for(int i=first;i<end;i++) if(mass[i]) {
            V p=x[i];
            if(weight[i]>0) p+=normals[i]*std::max(0.f,(planes[i]-p).dot(normals[i]))*weight[i]*.80f;
            p=arm_outside(p,limb[0],limb[1],0,i);
            p=arm_outside(p,limb[1],limb[2],1,i);
            p=outside(p,limb[2],limb[3],.044f);
            V l=inv.xform(p);
            if(l.y>.58f && l.y<1.42f) {
                if(p==x[i] && l.x*(side?-1:1)>std::max(.160f,skirt[i]*.91f)
                    && (side || l.x>.38f || l.y<.70f || l.y>1.24f || l.z>.43f || l.z<-.78f)) continue;
                float t=std::clamp((l.y-.86f)/.42f,0.f,1.f);
                float width=.16f-.034f*t*t*(3-2*t), z=l.z/.172f;
                float r=std::max(width*std::sqrt(std::max(0.f,1-z*z)),skirt[i]*.91f);
                if(side) l.x=std::min(-r,l.x);
                else {l.x=std::max(r,l.x);l+=saya(l)*.60f;}
            }
            V delta=(belt.xform(l)-x[i]).limit_length(.035f);
            if(delta.length_squared()>1e-8f) {
                float available=1;
                for(auto a:neighbors[i]) {
                    V d=x[i]-x[a.id];
                    if((d+delta).length_squared()<=a.limit*a.limit) continue;
                    float growth=d.normalized().dot(delta);
                    if(growth>0) available=std::min(available,std::max(.0045f,a.limit-d.length())/growth);
                }
                delta*=std::max(available,.63f*weight[i]);
            }
            x[i]+=delta;old[i]+=delta*.96f;
        }
    }
    // Shortest vector between finite segments in Jolt's local space.
    // Degenerate chords have no contact mass along the chord.
    void edge_hit(Link e,V *x,V *old,V start,V stop,float radius,int segment) {
        if(!arm_taper.is_empty()) radius=std::max(arm_taper[segment].x,arm_taper[segment].y)+.004f;
        int a=e.a,b=e.b;
        V lo=x[a].min(x[b])-V(radius,radius,radius), hi=x[a].max(x[b])+V(radius,radius,radius);
        for(int i=0;i<3;i++) if(std::min(start[i],stop[i])>hi[i] || std::max(start[i],stop[i])<lo[i]) return;
        JPH::Vec3 u=vec(x[b]-x[a]),v=vec(stop-start),w=vec(x[a]-start);
        float aa=u.LengthSq(),cc=v.LengthSq(),ab=u.Dot(v),ad=u.Dot(w),be=v.Dot(w);
        if(aa<1e-10f || cc<1e-10f) return;
        float det=aa*cc-ab*ab;
        float t=det>1e-12f?std::clamp((ab*be-cc*ad)/det,0.f,1.f):0.f;
        float s=(ab*t+be)/cc;
        if(s<0 || s>1) {
            s=std::clamp(s,0.f,1.f);
            t=std::clamp((ab*s-ad)/aa,0.f,1.f);
        }
        if(!arm_taper.is_empty()) radius=arm_radius(segment,s)+.004f;
        else if(segment==0) radius+=(upper_radius(s)+.004f-radius)
            *(crown_blend(a)*(1.f-t)+crown_blend(b)*t);
        JPH::Vec3 d=w+u*t-v*s;
        float length=d.Length();
        if(length>=radius || length<.0001f) return;
        V n=V(d.GetX(),d.GetY(),d.GetZ())/length;
        float m0=(1-t)*mass[a], m1=t*mass[b], mobility=m0*(1-t)+m1*t;
        if(mobility<.001f) return;
        V shift=n*std::min(.010f/std::max({1.f,m0,m1}),(radius-length)*.52f/mobility);
        x[a]+=shift*m0; old[a]+=shift*m0;
        x[b]+=shift*m1; old[b]+=shift*m1;
        if(m0>.03f) contact[a]=n;
        if(m1>.03f) contact[b]=n;
    }
    void manifold(V *x,V *old,const V *limb,Transform3D belt,Transform3D inv) {
        for(int i=first;i<end;i++) {
            contact[i]=V();
            if(weight[i]<.60f || !mass[i]) continue;
            V a=axis_point(x[i],limb[0],limb[1]),b=axis_point(x[i],limb[1],limb[2]);
            bool upper_arm=x[i].distance_squared_to(a)<x[i].distance_squared_to(b);
            V radial=x[i]-(upper_arm?a:b);
            float limit=upper_arm?.074f:.059f;
            float crown=upper_arm?crown_blend(i):0.f;
            if(!arm_taper.is_empty() || crown>0.f) {
                int segment=upper_arm?0:1;
                V axis=limb[segment+1]-limb[segment];
                float t=std::clamp((x[i]-limb[segment]).dot(axis)/std::max(1.e-9f,axis.length_squared()),0.f,1.f);
                limit=arm_taper.is_empty()?limit+(upper_radius(t)+.004f-limit)*crown:arm_radius(segment,t)+.008f;
            }
            float amount=std::clamp(limit-radial.dot(normals[i]),0.f,.021f);
            x[i]+=normals[i]*amount;old[i]+=normals[i]*amount;
            if(amount>.001f) contact[i]=normals[i];
        }
        for(auto e:edges) {
            edge_hit(e,x,old,limb[0],limb[1],.066f,0);
            edge_hit(e,x,old,limb[1],limb[2],.052f,1);
        }
        if(!side) for(int i=first;i<end;i++) if(contact[i]!=V()) {
            V guard=belt.basis.xform(saya(inv.xform(x[i])));
            guard-=contact[i]*std::min(0.f,guard.dot(contact[i]))*.86f;
            x[i]+=guard;old[i]+=guard;
        }
    }
    // Generate neighbourhoods, shear diagonals and geodesic attachments
    // on the spread material. Only the bend rest angles use the worn pose.
    JPH::Ref<Settings> topology;
    std::vector<Link> shear;
    float compliance=0;
    bool build_folds(const Points &spread,const Points &worn,float softness) {
        if(spread.size()!=N || worn.size()!=N || !(softness>0 && softness<100)) return false;
        topology=new Settings();
        for(int i=first;i<end;i++) {
            if(!spread[i].is_finite() || !worn[i].is_finite()) return false;
            topology->mVertices.emplace_back(point(spread[i]),JPH::Float3(0,0,0),mass[i]);
        }
        for(auto f:faces) {
            if((spread[f.b]-spread[f.a]).cross(spread[f.c]-spread[f.a]).length_squared()<1e-16) return false;
            topology->AddFace(Settings::Face(f.a-first,f.b-first,f.c-first));
        }
        Settings::VertexAttributes attr(0.f,1e-6f,softness,Settings::ELRAType::GeodesicDistance,1.03f);
        topology->CreateConstraints(&attr,1,Settings::EBendType::Dihedral);
        for(auto &e:topology->mEdgeConstraints) {
            int a=first+e.mVertex[0],b=first+e.mVertex[1];
            bool existing=false;
            for(auto v:neighbors[a]) if(v.id==b) existing=true;
            if(!existing) shear.push_back({a,b,e.mRestLength,std::min(e.mRestLength,worn[a].distance_to(worn[b]))});
        }
        for(int i=first;i<end;i++) topology->mVertices[i-first].mPosition=point(worn[i]);
        topology->CalculateBendConstraintConstants();
        UtilityFunctions::print("PANEL JPH edges/extra shear/bend/LRA ",int(topology->mEdgeConstraints.size()),"/",
            int(shear.size()),"/",int(topology->mDihedralBendConstraints.size()),"/",int(topology->mLRAConstraints.size()));
        return true;
    }
    // Signed gradient after Jolt SoftBodyMotionProperties::ApplyDihedralBendConstraints
    // (Jorrit Rouwe, MIT). Interleave with the inequality pass, bound motion
    // near collapsed triangles, and keep projection out of the free velocity.
    void folds(V *x,V *old) {
        for(const auto &h:topology->mDihedralBendConstraints) {
            int id[4];
            for(int j=0;j<4;j++) id[j]=first+h.mVertex[j];
            auto axis=vec(x[id[1]]-x[id[0]]);
            auto u=vec(x[id[2]]-x[id[0]]),v=vec(x[id[3]]-x[id[0]]);
            auto nx=axis.Cross(u), ny=v.Cross(axis);
            float ll=axis.LengthSq(), xx=nx.LengthSq(), yy=ny.LengthSq();
            if(ll<1e-9f || std::min(xx,yy)<ll*1e-6f) continue;
            float angle=JPH::Sign(ny.Cross(nx).Dot(axis))*JPH::ACosApproximate(nx.Dot(ny)/std::sqrt(xx*yy));
            float error=std::remainder(angle-h.mInitialAngle,6.283185307f);
            if(free_fold<1.f && std::all_of(id,id+4,[&](int j) { return free_point(j); })) error*=free_fold;
            if(!crown_flex.is_empty()) {
                float room=0.f;
                for(int j:id) room+=crown_flex[j]*.25f;
                error*=1.f-room*.75f;
            }
            float len=std::sqrt(ll);
            JPH::Vec3 g[4];
            g[2]=nx*(len/xx);g[3]=ny*(len/yy);
            g[0]=g[2]*(u.Dot(axis)/ll-1)+g[3]*(v.Dot(axis)/ll-1);
            g[1]=-g[0]-g[2]-g[3];
            float denom=h.mCompliance*compliance;
            for(int i=0;i<4;i++) denom+=mass[id[i]]*g[i].LengthSq();
            if(denom<1e-10f) continue;
            for(int i=0;i<4;i++) {
                int j=id[i];
                auto d=g[i]*(-error*mass[j]/denom);
                V shift=V(d.GetX(),d.GetY(),d.GetZ()).limit_length(.003f);
                x[j]+=shift;old[j]+=shift*.85f;
            }
        }
        for(auto &e:topology->mLRAConstraints) {
            int a=first+e.mVertex[0],b=first+e.mVertex[1];
            if(!mass[b]) continue;
            V chord=x[b]-x[a];
            V step=(chord.limit_length(e.mMaxDistance+.005f)-chord)*.45f;
            x[b]+=step;old[b]+=step;
        }
        for(auto e:shear) project(x,old,e,.48f);
    }
protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("transfer","positions","bind_points"), &SleevePanel::transfer);
        ClassDB::bind_method(D_METHOD("backend"), &SleevePanel::backend);
        ClassDB::bind_method(D_METHOD("solved_steps"), &SleevePanel::solved_steps);
        ClassDB::bind_method(D_METHOD("configure","model"), &SleevePanel::configure);
        ClassDB::bind_method(D_METHOD("damp","points","motion","stretch","bend"), &SleevePanel::damp);
        ClassDB::bind_method(D_METHOD("solve","points","history","limb","normal","plane","belt","skirt"), &SleevePanel::solve);
        ClassDB::bind_method(D_METHOD("supports","target"), &SleevePanel::supports);
        ClassDB::bind_method(D_METHOD("predict","points","history","args"), &SleevePanel::predict);
    }
public:
    // Best proper rotation of the incident edges (Horn quaternion fit).
    // Never write to simulation positions or the two Verlet histories.
    // Output is three columns per local site. Zero marks a degenerate fit.
    Points transfer(const Points &x,const Points &bind) const {
        Points result;
        if(!ready || x.size()!=N || bind.size()!=N) return result;
        result.resize(3*(end-first));
        V *out=result.ptrw();
        for(int i=first;i<end;i++) {
            JPH::Matrix<4,4> k;
            k.SetZero();
            for(auto link:neighbors[i]) {
                V p=bind[link.id]-bind[i];
                V q=(x[link.id]-x[i])/std::max(.0025f,p.length_squared());
                float dot=p.dot(q);
                V cross=p.cross(q);
                for(int a=0;a<3;a++) {
                    for(int b=a;b<3;b++)
                        k(a,b)+=p[a]*q[b]+q[a]*p[b]-(a==b ? dot : 0.f);
                    k(a,3)+=cross[a];
                }
                k(3,3)+=dot;
            }
            for(int a=1;a<4;a++) for(int b=0;b<a;b++) k(a,b)=k(b,a);
            auto vectors=JPH::Matrix<4,4>::sIdentity();
            JPH::Vector<4> values;
            int j=3*(i-first);
            out[j]=out[j+1]=out[j+2]=V();
            if(!JPH::EigenValueSymmetric(k,vectors,values)) continue;
            int best=0;
            for(int a=1;a<4;a++) if(values[a]>values[best]) best=a;
            float gap=values[best];
            for(int a=0;a<4;a++) if(a!=best) gap=std::min(gap,values[best]-values[a]);
            if(!(gap>1.e-5f)) continue;
            Quaternion rotation(vectors(0,best),vectors(1,best),vectors(2,best),vectors(3,best));
            Basis frame(rotation.normalized());
            for(int a=0;a<3;a++) out[j+a]=frame.get_column(a);
        }
        return result;
    }
    String backend() const {
        if(!ready) return "unconfigured";
        if(sweep) return "panel-sweep-v1";
        if(topology && !rim.empty()) return "panel-jph-rim-v1";
        return topology ? "panel-jph-dihedral-v1" : "panel-material-v1";
    }
    int64_t solved_steps() const { return steps; }
    bool configure(Dictionary data) {
        if(configured) return false;
        configured=true;
        sweep=data.get("sweep",false);
        arm_taper = data.get("arm_taper", PackedVector2Array());
        crown_contact = data.get("crown_contact", Floats());
        if(!crown_contact.is_empty() && crown_contact.size()!=N) return false;
        for(float v:crown_contact) if(!(v>=0.f && v<=1.f)) return false;
        crown_flex = data.get("crown_flex", Floats());
        if(!crown_flex.is_empty() && crown_flex.size()!=N) return false;
        for(float v:crown_flex) if(!(v>=0.f && v<=1.f)) return false;
        free_fold = data.get("free_fold", 1.f);
        if((!arm_taper.is_empty() && arm_taper.size()!=2) || !(free_fold>0.f && free_fold<=1.f)) return false;
        for(int i=0;i<arm_taper.size();i++) {
            V envelope(arm_taper[i].x,arm_taper[i].y,0);
            if(!envelope.is_finite() || envelope.x<.025f || envelope.x>.075f || envelope.y<.025f || envelope.y>.075f) return false;
        }
        Vector2i part=data["part"], span=data["span"];
        side=int(data["side"]); first=part.x; end=part.y;
        Floats im=data["mass"], lengths=data["reach"], arm=data["weight"], fold=data["folded"], areas=data["areas"], rad=data["radii"];
        Indices ids=data["anchors"], tri=data["tri"];
        Points points=data["blade"], src=data["edges"];
        Array joints=data["hinges"];
        if(first<0 || end<=first || end>N || (side!=0 && side!=1) || im.size()!=N ||
           lengths.size()!=N || arm.size()!=N || ids.size()!=N || fold.size()!=src.size() ||
           rad.size()!=11 || points.size()!=11 || span.x<0 || span.y<=span.x ||
           span.y>areas.size() || span.y>tri.size()/3) return false;
        for(int i=0;i<11;i++) { blade[i]=points[i]; radii[i]=rad[i]; }
        for(int i=first;i<end;i++) {
            if(!valid(ids[i]) || !(im[i]>=0 && im[i]<100) || !(lengths[i]>=0 && lengths[i]<3)) return false;
            anchor[i]=ids[i]; reach[i]=lengths[i]; mass[i]=im[i]; weight[i]=arm[i];
        }
        for(int i=span.x;i<span.y;i++) {
            int a=tri[3*i], b=tri[3*i+1], c=tri[3*i+2];
            if(!valid(a)||!valid(b)||!valid(c)||a==b||b==c||c==a||!(areas[i]>0)) return false;
            faces.push_back({a,b,c,2*areas[i]});
        }
        for(int i=0;i<joints.size();i++) {
            Vector4i q=joints[i];
            if(!valid(q.x)||!valid(q.y)||!valid(q.z)||!valid(q.w)) return false;
            hinges.push_back(q);
        }
        if(!links(src,edges,fold) || !links(data["bends"],bends) || !links(data["gaps"],gaps)) return false;
        for(auto e:edges) {
            float d=e.rest*1.065f+.001f;
            neighbors[e.a].push_back({e.b,d});
            neighbors[e.b].push_back({e.a,d});
        }
        if(data.has("rim")) {
            Indices loop=data["rim"];
            if(loop.size()!=0 && loop.size()!=12) return false;
            for(int j=0;j<loop.size();++j) {
                int i=loop[j], next=loop[(j+1)%loop.size()];
                if(!valid(i) || std::find(rim.begin(),rim.end(),i)!=rim.end()) return false;
                int count=0;
                for(auto f:faces) if((f.a==i || f.b==i || f.c==i) &&
                                     (f.a==next || f.b==next || f.c==next)) ++count;
                if(count!=1) return false;
                rim.push_back(i);
            }
        }
        reconcile=data["reconcile"];
        float softness=data["softness"];
        if(softness && !build_folds(data["spread"],data["worn"],softness)) return false;
        ready=true;
        return true;
    }
    Points damp(const Points &x,Points m,double stretch,double bend) const {
        if(!ready || x.size()!=N || m.size()!=N) return {};
        V *v=m.ptrw();
        for(auto e:edges) {
            int a=e.a,b=e.b;
            V d=x[b]-x[a];
            double ll=d.length_squared(), w=mass[a]+mass[b];
            if(!w || ll<1e-10) continue;
            V loss=d*((v[b]-v[a]).dot(d)*stretch/(ll*w));
            v[a]+=loss*mass[a];v[b]-=loss*mass[b];
        }
        for(auto q:hinges) {
            int a=q.x,b=q.y,c=q.z,d=q.w;
            V axis=x[b]-x[a],u=x[c]-x[a],w=x[d]-x[a];
            double ll=axis.length_squared();
            if(ll<1e-9) continue;
            V r=axis.cross(u),s=axis.cross(w);
            if(std::min(r.length_squared(),s.length_squared())<ll*1e-6) continue;
            V gc=r/r.length_squared(),gd=-s/s.length_squared();
            V gb=gc*(-axis.dot(u)/ll)-gd*(axis.dot(w)/ll),ga=-gc-gd-gb;
            double den=mass[a]*ga.length_squared()+mass[b]*gb.length_squared()+mass[c]*gc.length_squared()+mass[d]*gd.length_squared();
            if(den<=0) continue;
            double loss=(gc.dot(v[c]-v[a])+gd.dot(v[d]-v[a])+gb.dot(v[b]-v[a]))*bend/den;
            v[a]-=ga*(loss*mass[a]);v[b]-=gb*(loss*mass[b]);v[c]-=gc*(loss*mass[c]);v[d]-=gd*(loss*mass[d]);
        }
        return m;
    }
    Array solve(Points positions,Points history,const Points &limb,const Points &normal,
                const Points &plane,Transform3D belt,const Floats &skirt) {
        if(!predicted || !ready || positions.size()!=N || history.size()!=N || limb.size()!=(sweep?PalmCount:4) ||
           plane.size()!=N || normal.size()!=N || skirt.size()!=N) return {};
        auto inv=belt.affine_inverse();
        V *x=positions.ptrw(), *old=history.ptrw();
        for(int i=first;i<end;i++) { normals[i]=normal[i];planes[i]=plane[i]; }
        for(int k=0;k<8;k++) {
            for(size_t j=0;j<edges.size();j++) project(x,old,edges[k%2?edges.size()-1-j:j],1);
            if(!(k%2)) {
                for(auto e:bends) {
                    float gain=free_fold<1.f && free_point(e.a) && free_point(e.b)?free_fold:1.f;
                    if(!crown_flex.is_empty() && x[e.a].distance_squared_to(x[e.b])<e.rest*e.rest)
                        gain*=1.f-.95f*std::max(crown_flex[e.a],crown_flex[e.b]);
                    project(x,old,e,.24f*gain);
                }
                for(auto e:gaps) if(x[e.a].distance_squared_to(x[e.b])<e.rest*e.rest) project(x,old,e,.64f);
            }
            if(topology && k==3) folds(x,old);
            opening(x,old,limb.ptr());
            if(sweep) {
                if(k==0 || k==4) candidates(x,limb.ptr());
                project_faces(x,old);
            }
            if(k==1 || k==4 || k==6) for(int i=first;i<end;i++) if(mass[i]) {
                V arm=x[i]-x[anchor[i]], change=arm.limit_length(reach[i])-arm;
                x[i]+=change; old[i]+=change*.92f;
            }
            if(!(k%2)||k==5) collide(x,old,limb.ptr(),belt,inv,skirt.ptr());
        }
        if(sweep) candidates(x,limb.ptr());
        manifold(x,old,limb.ptr(),belt,inv);
        patch(x,old,limb.ptr());
        // Contact and strain projection edit the Verlet history. They can
        // leave a large velocity along a blocked direction, even on a
        // stationary surface. Remove only unrealized relative motion.
        if(reconcile) for(int i=first;i<end;i++) if(mass[i]) {
            V recorded=x[i]-old[i]-travel, realized=x[i]-origin[i];
            V error=recorded-realized;
            float ll=error.length_squared();
            if(ll>1.e-12f) old[i]+=error*(std::clamp(recorded.dot(error)/ll,0.f,1.f)*(1-retention));
        }
        predicted=false;
        ++steps;
        return Array::make(positions,history);
    }
    // Only targets with no available mobility are reconciled. Do not
    // propagate a wrist offset directly to any of the hanging points.
    Array supports(Points target) const {
        if(!ready || target.size()!=N) return {};
        Points initial=target;
        V *p=target.ptrw();
        float before=0,after=0;
        for(int k=0;k<=8;k++) for(auto e:edges) {
            int a=e.a,b=e.b;
            if(mass[a] || mass[b]) continue;
            V d=p[b]-p[a];
            float excess=d.length()-e.rest;
            if(k==0) before=std::max(before,initial[a].distance_to(initial[b])-e.rest);
            if(k==8) after=std::max(after,excess);
            if(excess<=0 || k==8) continue;
            V correction=d.normalized()*(.5f*excess);
            p[a]+=correction;p[b]-=correction;
        }
        float shift=0;
        for(int i=first;i<end;i++) shift=std::max(shift,p[i].distance_to(initial[i]));
        return Array::make(target,before,after,shift);
    }
    Array predict(Points pos,Points history,const Dictionary &args) {
        Points target=args["target"], step=args["motion"], normal=args["normal"], plane=args["plane"];
        Points previous_normals=args["previous_normals"], surface=args["surface"];
        if(!ready || pos.size()!=N || history.size()!=N || target.size()!=N || step.size()!=N ||
           normal.size()!=N || plane.size()!=N || previous_normals.size()!=N || surface.size()!=N) return {};
        if(sweep) {
            Points from=args["limb_start"];
            if(from.size()!=PalmCount || !topology || rim.size()!=12) return {};
            for(int k=0;k<PalmCount;k++) {
                if(!from[k].is_finite()) return {};
                limb_start[k]=from[k];
            }
            for(int i=first;i<end;i++) origin[i]=pos[i];
        }
        Basis basis=args["basis"];
        V carrier=args["carrier"], gravity=args["gravity"], air=args["air"];
        float gain=args["gain"], dt=args["dt"], ratio=args["ratio"];
        if(!(dt>0 && dt<.1f)) return {};
        compliance=1.f/(dt*dt);
        travel=carrier;
        retention=std::exp(-60.f*dt);
        int remaining=args["remaining"], back=args["back"];
        bool reset=args["reset"];
        V *d=step.ptrw();
        for(int i=first;i<end;i++) if(mass[i]) d[i]=((pos[i]-history[i])*ratio-carrier).limit_length(15*dt);
        step=damp(pos,step,args["stretch"],args["bend"]);
        V *x=pos.ptrw(), *old=history.ptrw();
        for(int i=first;i<end;i++) {
            if(!mass[i]) { x[i]=target[i]-step[i]*remaining;continue; }
            origin[i]=x[i];
            V delta=step[i];
            if(!reset) {
                V n=basis.xform(previous_normals[i]).normalized();
                float through=(delta+air).dot(n);
                delta-=n*through*std::min(.12f,std::abs(through)*.14f);
            }
            if(gain>0 && weight[i]>.01f) {
                V n=normal[i], slip=delta-surface[i];
                float gap=std::max(0.f,(x[i]-(plane[i]-surface[i]*back)).dot(n));
                float approach=-slip.dot(n);
                if(approach>gap) {
                    float reaction=(approach-gap)*weight[i]*gain;
                    delta+=n*reaction-slip.slide(n).limit_length(.38f*reaction);
                }
            }
            old[i]=x[i]-carrier;x[i]+=delta+gravity;
        }
        predicted=true;
        return Array::make(pos,history);
    }
};
