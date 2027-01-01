// Isolated verification extension. No access to Godot's internal Jolt world or types.
#include <Jolt/Jolt.h>
#include <Jolt/Math/Matrix.h>
#include <Jolt/Math/EigenValueSymmetric.h>
#include <Jolt/Geometry/ClosestPoint.h>
#include <algorithm>
#include <vector>
#include <Jolt/RegisterTypes.h>
#include <Jolt/Core/Factory.h>
#include <Jolt/Physics/PhysicsSystem.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Collision/Shape/CapsuleShape.h>
#include <Jolt/Physics/SoftBody/SoftBodyCreationSettings.h>
#include <Jolt/Physics/SoftBody/SoftBodyMotionProperties.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

namespace {
using namespace godot;
using Points = PackedVector3Array;
using Settings = JPH::SoftBodySharedSettings;
JPH::Vec3 vec(Vector3 v) { return {v.x,v.y,v.z}; }
JPH::Float3 point(Vector3 v) { return {v.x,v.y,v.z}; }
struct Layers : JPH::BroadPhaseLayerInterface, JPH::ObjectLayerPairFilter,
                JPH::ObjectVsBroadPhaseLayerFilter {
    JPH::uint GetNumBroadPhaseLayers() const override { return 1; }
    JPH::BroadPhaseLayer GetBroadPhaseLayer(JPH::ObjectLayer) const override {
        return JPH::BroadPhaseLayer(0);
    }
    bool ShouldCollide(JPH::ObjectLayer,JPH::ObjectLayer) const override { return true; }
    bool ShouldCollide(JPH::ObjectLayer,JPH::BroadPhaseLayer) const override { return true; }
};

class SleeveJolt : public RefCounted {
    GDCLASS(SleeveJolt, RefCounted)
    Layers layers;
    JPH::PhysicsSystem system;
    JPH::Body *cloth = nullptr;
    JPH::BodyID caps[7];
    bool relative=false;
    // Only one unregistered cloth uses these constraints. No shared cache or
    // asynchronous world step may read them during the pre-step update.
    JPH::Ref<Settings> pattern;
    JPH::Array<std::pair<float,float>> intervals;
    bool folded=false;
    static constexpr int count = 330;

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("use_folds"), &SleeveJolt::use_folds);
        ClassDB::bind_method(D_METHOD("use_rates"), &SleeveJolt::use_rates);
        ClassDB::bind_method(D_METHOD("prepare","material","faces","weights","initial"), &SleeveJolt::prepare);
        ClassDB::bind_method(D_METHOD("advance","pins","segments","delta_v","dt"), &SleeveJolt::advance);
    }
public:
    SleeveJolt() { system.Init(32,0,128,128,layers,layers,layers); }
    ~SleeveJolt() {
        auto &bi = system.GetBodyInterface();
        for (auto id : caps) if (!id.IsInvalid()) {
            bi.RemoveBody(id);
            bi.DestroyBody(id);
        }
        if (cloth) bi.DestroyBody(cloth->GetID());
    }
    void use_folds() { if (!cloth) folded=true; }
    void use_rates() { if (!cloth) relative=true; }
    bool prepare(Points material, PackedInt32Array faces, PackedFloat32Array weights, Points initial) {
        if (cloth || material.size()!=count || initial.size()!=count || weights.size()!=count ||
            !faces.size() || faces.size()%3 || faces.size()>3000) return false;
        JPH::Ref<Settings> s = new Settings();
        int pins=0;
        for (int i=0;i<count;++i) {
            if (!initial[i].is_finite() || !material[i].is_finite()) return false;
            bool fixed=weights[i]==0;
            pins+=fixed;
            s->mVertices.emplace_back(point(material[i]),JPH::Float3(0,0,0),fixed?0.f:302.f/.52f);
        }
        if (pins!=28) return false;
        for (int i=0;i<faces.size();i+=3) {
            int a=faces[i], b=faces[i+1], c=faces[i+2];
            if (a<0||b<0||c<0||a>=count||b>=count||c>=count ||
                (material[b]-material[a]).cross(material[c]-material[a]).length_squared()<1e-16) return false;
            s->AddFace(Settings::Face(a,b,c));
        }
        Settings::VertexAttributes attr(0.f,1e-6f,25.f,Settings::ELRAType::GeodesicDistance,1.03f);
        s->CreateConstraints(&attr,1,Settings::EBendType::Dihedral);
        s->Optimize();
        UtilityFunctions::print("JPH edges/bend/lra ",int(s->mEdgeConstraints.size()),"/",
            int(s->mDihedralBendConstraints.size()),"/",int(s->mLRAConstraints.size()));
        // Do not remeasure the fabric in the dressed starting pose.
        for (int i=0;i<count;++i) s->mVertices[i].mPosition=point(initial[i]);
        if (folded) {
            pattern=s;
            for (auto &edge : s->mEdgeConstraints) {
                auto chord=initial[edge.mVertex[0]].distance_to(initial[edge.mVertex[1]]);
                intervals.emplace_back(std::min(chord,edge.mRestLength),edge.mRestLength);
            }
            s->CalculateBendConstraintConstants();
        }
        JPH::SoftBodyCreationSettings config(s,JPH::RVec3::sZero(),JPH::Quat::sIdentity(),0);
        config.mNumIterations=24;
        config.mUpdatePosition=false;
        config.mLinearDamping=relative?0.f:.12f;
        if (relative) config.mMaxLinearVelocity=15.f;
        config.mVertexRadius=.003f;
        cloth=system.GetBodyInterface().CreateSoftBody(config);
        return cloth!=nullptr;
    }
    Points advance(Points pins, Points segments, Vector3 delta_v, double dt) {
        if (!cloth || pins.size()!=count || segments.size()!=14 || !(dt>0 && dt<.2)) return {};
        auto &bi=system.GetBodyInterface();
        constexpr float radii[]={.060f,.047f,.044f,.060f,.047f,.044f,.148f};
        for (int i=0;i<7;++i) {
            auto a=vec(segments[i*2]), b=vec(segments[i*2+1]);
            auto center=(a+b)*.5f;
            auto q=JPH::Quat::sFromTo(JPH::Vec3::sAxisY(),(b-a).NormalizedOr(JPH::Vec3::sAxisY()));
            if (caps[i].IsInvalid()) {
                auto shape=new JPH::CapsuleShape(std::max(.001f,(b-a).Length()*.5f),radii[i]);
                JPH::BodyCreationSettings spec(shape,center,q,JPH::EMotionType::Static,0);
                caps[i]=bi.CreateAndAddBody(spec,JPH::EActivation::DontActivate);
            } else bi.SetPositionAndRotation(caps[i],center,q,JPH::EActivation::DontActivate);
        }
        auto &mp=*static_cast<JPH::SoftBodyMotionProperties*>(cloth->GetMotionProperties());
        auto &v=mp.GetVertices();
        for (int i=0;i<count;++i) {
            if (v[i].mInvMass==0) v[i].mVelocity=(vec(pins[i])-v[i].mPosition)/float(dt);
            else v[i].mVelocity+=vec(delta_v);
        }
        if (relative) {
            // Same axial strain-rate loss as the local solver. Dampen along
            // physical edges only, not against a stationary reference.
            const float loss=1.f-std::exp(-19.f*float(dt));
            for (const auto &edge : mp.GetSettings()->mEdgeConstraints) {
                auto &a=v[edge.mVertex[0]], &b=v[edge.mVertex[1]];
                float weight=a.mInvMass+b.mInvMass;
                auto d=b.mPosition-a.mPosition;
                if (weight<=0 || d.LengthSq()<1e-10f) continue;
                auto push=d*((b.mVelocity-a.mVelocity).Dot(d)*loss/(weight*d.LengthSq()));
                a.mVelocity+=push*a.mInvMass;
                b.mVelocity-=push*b.mInvMass;
            }
        }
        // Approximate slack once per tick. Keep both bounds immutable.
        // Jolt still solves equalities inside the step, not unilateral limits.
        if (folded) {
            size_t i=0;
            for (auto &edge : pattern->mEdgeConstraints) {
                float d=(v[edge.mVertex[0]].mPosition-v[edge.mVertex[1]].mPosition).Length();
                auto bounds=intervals[i++];
                edge.mRestLength=std::max(bounds.first,std::min(d,bounds.second));
            }
        }
        mp.CustomUpdate(float(dt),*cloth,system);
        Points out;
        out.resize(count);
        auto ptr=out.ptrw();
        for (int i=0;i<count;++i) {
            auto p=v[i].mPosition;
            ptr[i]=Vector3(p.GetX(),p.GetY(),p.GetZ());
        }
        return out;
    }
};

#include "panel.hpp"

void init(ModuleInitializationLevel level) {
    if (level!=MODULE_INITIALIZATION_LEVEL_SCENE) return;
    JPH::RegisterDefaultAllocator();
    JPH::Factory::sInstance=new JPH::Factory();
    JPH::RegisterTypes();
    GDREGISTER_CLASS(SleeveJolt);
    GDREGISTER_CLASS(SleevePanel);
}
void stop(ModuleInitializationLevel level) {
    if (level!=MODULE_INITIALIZATION_LEVEL_SCENE) return;
    JPH::UnregisterTypes();
    delete JPH::Factory::sInstance;
    JPH::Factory::sInstance=nullptr;
}
}
extern "C" GDExtensionBool GDE_EXPORT sleeve_init(GDExtensionInterfaceGetProcAddress get,
        GDExtensionClassLibraryPtr lib,GDExtensionInitialization *config) {
    godot::GDExtensionBinding::InitObject loader(get,lib,config);
    loader.register_initializer(init);
    loader.register_terminator(stop);
    loader.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return loader.init();
}
