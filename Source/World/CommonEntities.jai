PropEntity :: struct @Entity
{
    using #as  primEntity: PrimitiveEntity; @FGDIgnore

    model:     Asset_Ref(ModelAsset);          @Replicated @FGDModel @"?Path to the model asset for this entity."
    materials: [..]Asset_Ref(MaterialAsset);   @Replicated @"?Materials to use for the model, separated by semicolons."

    update = (e: *Entity, dt: float64)
    {
        using prop := cast(*PropEntity) e;
        prop.transform.rotation.y += xx (10 * dt);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        prop := cast(*PropEntity) e;

        if (prop.model.asset)
            draw_model(renderer, prop.model.asset, *prop.transform, prop.materials);

        w, h := measure_string(renderer.defaultFont.asset, "Monkey");
        textTf := prop.transform;
        textTf.position.y += 2.0;
        draw_text(renderer, "Monkey", *textTf, renderer.defaultFont.asset, Vector4.{1, 1, 1, 1});
    };

    destroy = (e: *Entity)
    {
        using prop := cast(*PropEntity) e;
        array_free(prop.materials);
    };
}

#scope_file

#import "Basic";
