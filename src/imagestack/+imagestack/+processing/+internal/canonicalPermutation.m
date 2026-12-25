function permutation = canonicalPermutation(dimensionOrder)
%canonicalPermutation Permutation from a stack dimension order to YXCZT.
%
%   permute(data, permutation) rearranges data in dimensionOrder to YXCZT,
%   and ipermute reverses it. A letter that dimensionOrder lacks becomes a
%   dimension of length 1.
%
%   Example: canonicalPermutation('YXT') is [1 2 4 5 3].

    [~, permutation] = ismember('YXCZT', dimensionOrder);
    isMissing = permutation == 0;
    permutation(isMissing) = numel(dimensionOrder) + (1:nnz(isMissing));
end
