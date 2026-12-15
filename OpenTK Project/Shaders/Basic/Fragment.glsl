#version 450 core

struct Triangle 
{
    vec4 a, b, c, normal, origin;// minPoint, maxPoint, centroidPoint, color, orientation; dunno if i'm gonna use again
};
struct Node
{
    //Triangle Triangles[];
    int Left, Right, Parent, Self;
    //both 0,0,0,0
    vec4 Min, Max;
    Triangle triangle1, triangle2, triangle3, triangle4;
    int isChecked;
    int pad0; // coconuts
    int pad1;
    int pad2;
};

layout(std430, binding = 0) buffer Nodes
{
    Node nodes[];
};
in vec4 fColor;
in vec3 fPos;
uniform vec3 cameraPos;
uniform vec3 sunDirection;
uniform int triangleOffset;
uniform vec4 sunOrigin;
out vec4 color;


void main(){
    vec3 lightPos = cameraPos.xyz;
    float lightRadius = 10000;
    if (sunOrigin.w != 0)
    {
        lightPos = sunOrigin.xyz;
    }
        int val = 0;
        if (sunOrigin.w == 0)
        {
            val = 1;
        }
    float darkFactor = clamp(distance(fPos, lightPos) / lightRadius, 0.0, 1.0);
    if (darkFactor > 0.9) {
        darkFactor = 0.9;
    }
    vec4 darkFragColor = fColor * (1 - darkFactor);
    vec3 directionToSun = vec3(0, 0, 0);
    color = darkFragColor;
    if (sunOrigin.w != 0) 
    {
        directionToSun = sunOrigin.xyz - fPos;
        if (length(directionToSun) < 0.9) // a little more than the max distance inside the cube sun 
        {
            return;
        }
        directionToSun = normalize(directionToSun);
    }
    else  
    {
        directionToSun = sunDirection;
    }
    // if current primitive points in the same direction as either the sun or camera, as in dot() > 0, skip. If point is same direction as sun, go to other shadow part.
        float shortestRayLength = 3.4e38;
        int index = 0;
        vec3 inverseDirection = 1/directionToSun;
        vec3 OriginInverseDirection = -fPos * inverseDirection;

        while (true)
        {
            if (nodes[index].isChecked == 1)
            {
                if (nodes[nodes[index].Parent].Left == index)
                {
                    index = nodes[nodes[index].Parent].Right;
                }
                if (nodes[nodes[index].Parent].Right == index)
                {
                    if (nodes[index].Parent == 0)
                    {
                        break;
                    }
                    else 
                    {
                        index = nodes[index].Parent;
                    }
                }
            }
            // vectors that describes the rays that may or may not intersect with AABB
            vec3 rayEntry = (nodes[index].Min.xyz - fPos) / directionToSun;
            vec3 rayExit = (nodes[index].Max.xyz - fPos) / directionToSun;

            // vectors that turn the rays into the smallest/biggest points where the ray intersects
            vec3 entry = min(rayEntry, rayExit); // component-wise
            vec3 exit = max(rayEntry, rayExit);

            // vector that takes the biggest of the small values to get the latest possible entry
            float tEntry = max(max(entry.x, entry.y), entry.z);
            // vector that takes the smallest of the big values to get the earliest possible exit
            float tExit  = min(min(exit.x, exit.y), exit.z);
            bool doContinue = false;
            bool doBreak = false;
            // This way, we compare the smallest exit with the biggest entry, which, for a true intersection, will always lead to a smaller entry + if the hit is behind
            if (tEntry > tExit || tExit <= 0) // no hit
            {
                nodes[index].isChecked = 1;
                if (index == 0)
                {
                    // missed first node, not hits
                    break;
                }
                while (true)
                {
                    if (nodes[nodes[index].Parent].Left == index) 
                    {
                        // missed left node, go to right
                        index = nodes[nodes[index].Parent].Right;
                        doContinue = true;
                        break;
                    }
                    // we're in a right node, and we missed it.
                    index = nodes[index].Parent;
                    if (index == 0)
                    {
                        doBreak = true;
                        break;
                    }
                    doContinue = true;
                }
            }
            if (doBreak)
            {
                break;
            }
            if (doContinue) 
            {
                continue;
            }
            int trianglesCount = 0;
            if (nodes[index].triangle1.a.w != 1.0f)
            {
                trianglesCount++;
            }
            if (nodes[index].triangle2.a.w != 1.0f)
            {
                trianglesCount++;
            }
            if (nodes[index].triangle3.a.w != 1.0f)
            {
                trianglesCount++;
            }
            if (nodes[index].triangle4.a.w != 1.0f)
            {
                trianglesCount++;
            }
            if (trianglesCount > 0)
            {
                // whats the shortest intersecting triangle?
                for (int i = 0; i < trianglesCount; i++)
                {
                    Triangle triangle;
                    switch (i) 
                    {
                        case 0:
                            triangle = nodes[index].triangle1;
                            break;
                        case 1:
                            triangle = nodes[index].triangle2;
                            break;
                        case 2:
                            triangle = nodes[index].triangle3;
                            break;
                        case 3: 
                            triangle = nodes[index].triangle4;
                            break;
                    }

                    // plane intersection test
                    vec3 planeOriginVector = triangle.a.xyz + triangle.origin.xyz;
                    vec3 normal = triangle.normal.xyz;
                    float tDenom = dot(normal, directionToSun);
                    if (abs(tDenom) < 1e-8) continue; 
                    float rayLength = dot((planeOriginVector - fPos), normal) / (tDenom);
                    if (rayLength < 1)
                    {
                        continue;
                    }
                    vec3 point = fPos + rayLength * directionToSun;

                    // triangle intersection test
                    vec3 v0 = triangle.b.xyz - planeOriginVector + triangle.origin.xyz;
                    vec3 v1 = triangle.c.xyz - planeOriginVector + triangle.origin.xyz;
                    vec3 v2 = point - planeOriginVector;

                    float d00 = dot(v0, v0);
                    float d01 = dot(v0, v1);
                    float d11 = dot(v1, v1);
                    float d20 = dot(v2, v0);
                    float d21 = dot(v2, v1);

                    float denom = d00 * d11 - d01 * d01; // zero only for a truly degenerate triangle

                    float scaler1 = (d11 * d20 - d01 * d21) / denom;
                    float scaler2 = (d00 * d21 - d01 * d20) / denom;

                    if (scaler1 < 0.0 || scaler2 < 0.0 || scaler1 + scaler2 > 1.0 || denom == 0)
                    {
                        continue;
                    }
                    if (rayLength < shortestRayLength) 
                    {
                        shortestRayLength = rayLength;
                    }
                }
                 while (true)
                {
                    nodes[index].isChecked = 1;
                    if (nodes[nodes[index].Parent].Left == index) 
                    {
                        // missed left node, go to right
                        index = nodes[nodes[index].Parent].Right;
                        doContinue = true;
                        break;
                    }
                    // we're in a right node, and we missed it.
                    index = nodes[index].Parent;
                    nodes[index].isChecked = 1;
                    doContinue;
                    if (index == 0)
                    {
                        doBreak = true;
                        break;
                    }
                }
                if (doBreak)
                {
                    break;
                }
                if (doContinue)
                {
                    continue;
                }
            }
            else 
            {
                if (nodes[index].Left != 0){
                    index = nodes[index].Left;
                    continue;
                }
                if (nodes[nodes[index].Parent].Left == index)
                {
                    // left child no triangles, skip to Right
                    index = nodes[nodes[index].Parent].Right;
                }
                else 
                {
                    index = nodes[index].Parent;
                    nodes[index].isChecked = 1;
                    continue;
                }
            }
         }
    if (shortestRayLength < 3.4e38) 
    {
        color = darkFragColor * clamp(0.4, 0.4f, 1.0f); // set to function of raylength
    }
}